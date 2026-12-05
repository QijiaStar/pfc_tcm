/**
 * @file    PFC_TCM.c
 * @brief   四相交错 TCM（三角电流模式）图腾柱 PFC —— 主从式开环交错
 *
 * 每个图腾柱相都是一个 boost 单元：电网电压 <-> 电感 La_k <-> 桥臂中点。
 * 半周期内只有一相的高频桥臂在斩波，另一只管子常关（体二极管续流）。
 *
 * 1) 极性：v_ac > +v_hyst 判为正半周，< -v_hyst 判为负半周。翻转时先关掉
 *    所有高频管、把工频桥臂也关断 t_blank 时间，避免换向瞬间直通。
 *
 * 2) TCM：恒导通 time_On。高频管导通 time_On 后关断，电感电流经体二极管
 *    向母线放电；一旦检测到电流回到零（考虑续流二极管的单向性，判据是
 *    折算电流 i_cond = pol*i_L <= 0）立即再次导通。
 *         I_pk    = ton*|v_ac|/L
 *         I_avg   = ton*|v_ac|/(2L)   （开关周期平均）
 *
 * 3) 交错（本文重点）：只有主相（相 1）做过零检测；主相每次开通时，把
 *    “上一开关周期 T_m” 记下来，并从相 k 安排在主相开通后 k/N*T_m 开通，
 *    导通时间同样为 ton。从相不需要电流采样，符合论文的 master-slave
 *    开环同步方法（Huber, TPEL 2008, Sec. II-A）。
 *
 * 4) 保护：i_limit 逐周期限流（只用主相电流），参数非法时通过 errorMessage
 *    中止仿真。
 */
#include "Includes.h"

/** 取较大值 */
static double pfcmax(double a, double b)
{
    return (a > b) ? a : b;
}

/** 判断是否为有限数（NaN/Inf 防护） */
static int pfc_is_finite(double x)
{
    return (x == x) && (x < 1e300) && (x > -1e300);
}

void PFC_TCM_Init(PFC_TCM_REG* p, double* st)
{
    int k;

    p->V_Ac       = 0.0;
    p->Pwm_Lf_Hi  = 0.0;
    p->Pwm_Lf_Lo  = 0.0;
    p->Pol        = 0.0;
    p->I_Cond     = 0.0;
    p->T_Master   = 0.0;

    for (k = 0; k < PFC_TCM_PHASE_NUM; k++) {
        p->I_L[k]       = 0.0;
        p->Pwm_Hf_Up[k] = 0.0;
        p->Pwm_Hf_Lo[k] = 0.0;
        p->Hf_On[k]     = 0.0;
        p->T_Due[k]     = -1.0;
    }

    if (st != 0) {
        st[ST_POLARITY] = 0.0;
        st[ST_HF_ON]    = 0.0;
        st[ST_T_EDGE]   = 0.0;
        st[ST_T_BLANK]  = 0.0;
        st[ST_T_ON_PREV] = 0.0;
        st[ST_T_MASTER]  = 0.0;
        for (k = 0; k < PFC_TCM_PHASE_NUM - 1; k++) {
            st[ST_S_ON + k]   = 0.0;
            st[ST_S_EDGE + k] = 0.0;
            st[ST_S_DUE + k]  = -1.0;
            st[ST_S_TRIM + k] = 0.0;
        }
    }
}

int PFC_TCM_CheckParam(const double* par, const char** msg)
{
    if (!pfc_is_finite(par[PAR_TON]) || (par[PAR_TON] <= 0.0)) {
        *msg = "pfc_tcm: parameter 0 (ton) must be > 0";
        return 0;
    }
    if (!pfc_is_finite(par[PAR_V_HYST]) || (par[PAR_V_HYST] < 0.0)) {
        *msg = "pfc_tcm: parameter 2 (v_hyst) must be >= 0";
        return 0;
    }
    if (!pfc_is_finite(par[PAR_T_BLANK]) || (par[PAR_T_BLANK] < 0.0)) {
        *msg = "pfc_tcm: parameter 3 (t_blank) must be >= 0";
        return 0;
    }
    return 1;
}

void PFC_TCM_Func(PFC_TCM_REG* p, const double* par, double* st, double t)
{
    const double time_on   = par[PAR_TON];
    const double off_min   = par[PAR_TOFF_MIN];
    const double v_hyst    = par[PAR_V_HYST];
    const double t_blank   = par[PAR_T_BLANK];
    const double i_limit   = par[PAR_I_LIMIT];
    /* 过零判据阈值：允许给一个小的正值（提前开通），
       用来抵消电流传感器零漂/采样延迟，避免电流停在 0 附近时永远等不到开通。
       负值没有物理意义（体二极管不会反向导通），一律钳成 0。 */
    const double i_zero    = pfcmax(par[PAR_I_ZERO], 0.0);

    double pol       = st[ST_POLARITY];
    double hf        = st[ST_HF_ON];
    double t_edge    = st[ST_T_EDGE];
    double t_blank_end = st[ST_T_BLANK];
    double t_on_prev = st[ST_T_ON_PREV];
    double i_cond;
    int    blanked;
    int    k;

    /* ---------------- 1. 极性判定（带滞环） ---------------- */
    if (p->V_Ac > v_hyst) {
        pol = 1.0;
    } else if (p->V_Ac < -v_hyst) {
        pol = -1.0;
    }

    /* ---------------- 2. 极性翻转 -> 换向屏蔽 ---------------- */
    if (pol != st[ST_POLARITY]) {
        st[ST_POLARITY] = pol;
        t_blank_end     = t + t_blank;
        hf              = 0.0;
        t_edge          = t;
        t_on_prev       = 0.0;          /* 屏蔽结束后的首拍不能用旧时刻算周期 */
        st[ST_T_ON_PREV] = 0.0;
        p->T_Master     = 0.0;
        for (k = 0; k < PFC_TCM_PHASE_NUM - 1; k++) {
            st[ST_S_ON + k]   = 0.0;
            st[ST_S_EDGE + k] = t;
            st[ST_S_DUE + k]  = -1.0;
            st[ST_S_TRIM + k] = 0.0;
        }
    }

    /* ---------------- 3. 换向屏蔽窗口 ---------------- */
    blanked = ((pol == 0.0) || (t < t_blank_end)) ? 1 : 0;

    if (blanked) {
        hf     = 0.0;
        t_edge = t;
        for (k = 0; k < PFC_TCM_PHASE_NUM - 1; k++) {
            st[ST_S_ON + k]  = 0.0;
            st[ST_S_DUE + k] = -1.0;
        }
    } else {
        /* ---------------- 4. 主相 TCM ---------------- */
        i_cond = (pol > 0.0) ? p->I_L[0] : -p->I_L[0];
        p->I_Cond = i_cond;

        if (hf != 0.0) {
            if ((t - t_edge) >= time_on) {
                hf     = 0.0;
                t_edge = t;
            } else if ((i_limit > 0.0) && (i_cond > i_limit)) {
                hf     = 0.0;            /* 逐周期限流 */
                t_edge = t;
            }
        } else if ((t - t_edge) >= off_min) {
            if (i_cond <= i_zero) {
                double t_m      = t - t_on_prev;
                double t_master = st[ST_T_MASTER];

                hf     = 1.0;
                t_edge = t;

                /* 相锁环（PLL）：用上一拍实测的相位误差修正从相的导通时间。
                   相位准了，从相电流就会在自己的相位时刻自然过零，不必"等到过零
                   再开通"（那样会锁相成同相）；导通时间修正量很小（<=10% ton），
                   只用来把相位拉回 k/N，不影响电流均衡。 */
                if ((t_master > 0.0) && (t_on_prev > 0.0)) {
                    const double db = 0.02 * t_master;          /* 死区，避免被噪声带偏 */

                    for (k = 0; k < PFC_TCM_PHASE_NUM - 1; k++) {
                        double phi = st[ST_S_EDGE + k] - t_on_prev;  /* 实测相位 */
                        double th  = ((double)(k + 1) / (double)PFC_TCM_PHASE_NUM) * t_master;
                        double e   = phi - th;
                        double tr;

                        while (e >  0.5 * t_master) { e -= t_master; }   /* 折到 +-T/2 */
                        while (e < -0.5 * t_master) { e += t_master; }
                        if ((e < db) && (e > -db)) { e = 0.0; }
                        tr = st[ST_S_TRIM + k] - 0.25 * e;
                        if (e == 0.0) { tr *= 0.99; }   /* 相位已锁：修正量缓慢回零，避免长期偏置 */
                        if (tr >  0.03 * time_on) { tr =  0.03 * time_on; }
                        if (tr < -0.03 * time_on) { tr = -0.03 * time_on; }
                        st[ST_S_TRIM + k] = tr;
                    }
                }

                /* 周期估计：用"上一周期"（开环交错的标准做法），只在合理范围内刷新 */
                if ((t_on_prev > 0.0) && (t_m > 0.0) && (t_m < 5.0e-3)) {
                    t_master = t_m;
                }
                t_on_prev = t;                   /* 每次都更新，下一次测量才有效 */
                if (t_master > 0.0) {
                    p->T_Master = t_master;
                    for (k = 0; k < PFC_TCM_PHASE_NUM - 1; k++) {
                        st[ST_S_DUE + k] = t
                            + ((double)(k + 1) / (double)PFC_TCM_PHASE_NUM) * t_master;
                    }
                }
                st[ST_T_MASTER] = t_master;
            }
        }

        /* ---------------- 5. 从相（主从式开环交错 + 各自过零） ---------------- */
        /* 规则：
           a) 从相必须等自己的电流过零才开通，否则会进入 CCM，电流/功率越滚越大；
           b) 相位由主相上一周期 T 排定：第 k 相相位时刻 = 主相开通时刻 + k/N*T；
           c) 同一采样点最多放通一相。多个从相撞到同一采样点时，只让 due 最早
              且已过零的那一相开通，其余留到下个采样点（相差 1 个 Ts）。这样它们
              不会永远同拍——否则四相会"锁相"成两相甚至一相，交错彻底失效。 */
        {
            int    fire_k   = -1;
            double fire_due = 0.0;

            for (k = 0; k < PFC_TCM_PHASE_NUM - 1; k++) {
                double s_due    = st[ST_S_DUE + k];
                double i_cond_k = (pol > 0.0) ? p->I_L[k + 1] : -p->I_L[k + 1];

                if ((st[ST_S_ON + k] == 0.0) && (s_due >= 0.0) && (t >= s_due)
                    && (i_cond_k <= i_zero + 1.0e-6)) {
                    if ((fire_k < 0) || (s_due < fire_due)) {
                        fire_k   = k;
                        fire_due = s_due;
                    }
                }
            }

            for (k = 0; k < PFC_TCM_PHASE_NUM - 1; k++) {
                double s_on   = st[ST_S_ON + k];
                double s_edge = st[ST_S_EDGE + k];
                double s_due  = st[ST_S_DUE + k];

                if (s_on != 0.0) {
                    if ((t - s_edge) >= (time_on + st[ST_S_TRIM + k])) {
                        s_on = 0.0;                   /* 恒导通时间到，关断 */
                        /* 注意：此处不清 s_due。若相位间隔小于 ton（接近过零），
                           主相已经排好下一拍的开通时刻，必须保留，否则从相会丢拍。 */
                    }
                } else if ((k == fire_k) && (s_due >= 0.0) && (t >= s_due)) {
                    s_on   = 1.0;                     /* 到相位时刻且本相已过零，开通 */
                    s_edge = t;
                    st[ST_S_DUE + k] = -1.0;
                }
                st[ST_S_ON + k]   = s_on;
                st[ST_S_EDGE + k] = s_edge;
            }
        }
    }
    if (blanked) {
        p->I_Cond = 0.0;
    }

    /* ---------------- 6. 输出（极性决定哪只管子工作） ---------------- */
    for (k = 0; k < PFC_TCM_PHASE_NUM; k++) {
        double on = (k == 0) ? hf : st[ST_S_ON + k - 1];

        p->Hf_On[k]     = on;
        p->T_Due[k]     = (k == 0) ? t_edge : st[ST_S_DUE + k - 1];
        p->Pwm_Hf_Up[k] = ((on != 0.0) && (pol < 0.0)) ? 1.0 : 0.0;
        p->Pwm_Hf_Lo[k] = ((on != 0.0) && (pol > 0.0)) ? 1.0 : 0.0;
    }
    p->Pwm_Lf_Hi = ((blanked == 0) && (pol < 0.0)) ? 1.0 : 0.0;
    p->Pwm_Lf_Lo = ((blanked == 0) && (pol > 0.0)) ? 1.0 : 0.0;

    /* ---------------- 7. 写回状态 ---------------- */
    st[ST_HF_ON]     = hf;
    st[ST_T_EDGE]    = t_edge;
    st[ST_T_BLANK]   = t_blank_end;
    st[ST_T_ON_PREV] = t_on_prev;
}
