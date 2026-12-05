#include "../00_Include/Includes.h"

/* ------------------------------ 小工具 ----------------------------------- */
static double pfcmin(double a, double b) { return (a < b) ? a : b; }

/* NaN 自检：v != v 只在 NaN 时为真（避免引入 math.h / libm 依赖） */
static int pfc_is_finite(double x) { return (x == x) && (x < 1e300) && (x > -1e300); }

/*============================================================================
 * 初始化：PLECS 的 plecsStart 时 inputs[] 内容未定义，只能清状态和输出
 *============================================================================*/
void PFC_TCM_Init(PFC_TCM_REG* p, double* st)
{
    p->V_Ac     = 0.0;
    p->I_L      = 0.0;
    p->Pwm_Hf_Hi = 0.0; /* 默认全部关断，安全起步 */
    p->Pwm_Hf_Lo = 0.0;
    p->Pwm_Lf_Hi = 0.0;
    p->Pwm_Lf_Lo = 0.0;
    p->Pol       = 0.0;
    p->Hf_On     = 0.0;
    p->I_Cond    = 0.0;

    st[ST_POLARITY] = 0.0; /* 极性未知，等第一个采样判断 */
    st[ST_HF_ON]    = 0.0;
    st[ST_T_EDGE]   = 0.0;
    st[ST_T_BLANK]  = 0.0;
}

/*============================================================================
 * 参数合法性检查
 *============================================================================*/
int PFC_TCM_CheckParam(const double* par, const char** err)
{
    if (!(par[PAR_TON] > 0.0))
    {
        *err = "pfc_tcm: parameter 0 (ton) must be > 0";
        return 0;
    }
    if (!(par[PAR_V_HYST] >= 0.0))
    {
        *err = "pfc_tcm: parameter 2 (v_hyst) must be >= 0";
        return 0;
    }
    if (par[PAR_T_BLANK] < 0.0)
    {
        *err = "pfc_tcm: parameter 3 (t_blank) must be >= 0";
        return 0;
    }
    return 1;
}

/*============================================================================
 * 每个采样周期：极性判断 -> 换向屏蔽 -> 恒导通 + 过零开通状态机 -> 输出
 *============================================================================*/
void PFC_TCM_Func(PFC_TCM_REG* p, const double* par, double* st, double t)
{
    const double now      = t;
    const double ton      = par[PAR_TON];
    const double toff_min = par[PAR_TOFF_MIN];
    const double v_hyst   = par[PAR_V_HYST];
    const double t_blank  = par[PAR_T_BLANK];
    const double i_limit  = par[PAR_I_LIMIT];
    const double i_zero   = par[PAR_I_ZERO];

    const double v_ac = p->V_Ac;
    const double i_l  = p->I_L;

    double pol;         /* 本采样周期的工频极性           */
    double i_cond;      /* 折算到"导通方向"的电感电流      */
    double hf_on;       /* 斩波管状态                     */
    double t_edge;      /* 斩波管最近一次开关沿时刻        */
    double t_blank_end; /* 屏蔽窗口结束时刻               */
    int    blanked;     /* 当前是否处于屏蔽/待定窗口       */

    /* 输入非法（NaN/Inf）时直接封锁输出，避免把坏数据带进状态机 */
    if (!pfc_is_finite(v_ac) || !pfc_is_finite(i_l))
    {
        p->Pwm_Hf_Hi = p->Pwm_Hf_Lo = p->Pwm_Lf_Hi = p->Pwm_Lf_Lo = 0.0;
        p->Hf_On = 0.0;
        return;
    }

    /* ------------------------------ 读回状态 ----------------------------- */
    pol         = st[ST_POLARITY];
    hf_on       = st[ST_HF_ON];
    t_edge      = st[ST_T_EDGE];
    t_blank_end = st[ST_T_BLANK];

    /* ---------------------- 1. 工频极性判断（带滞环） -------------------- */
    if (v_ac > v_hyst)
    {
        pol = +1.0;
    }
    else if (v_ac < -v_hyst)
    {
        pol = -1.0;
    }
    /* 落在 |v_ac| <= v_hyst 的滞环带内：保持上一次极性不变 */

    /* 极性翻转 -> 立即封锁斩波，并打开换向屏蔽窗口 */
    if (pol != st[ST_POLARITY])
    {
        st[ST_POLARITY] = pol;
        t_blank_end     = now + t_blank;
        hf_on           = 0.0; /* 先关斩波，再换工频管 */
        t_edge          = now;
    }

    /* ------------------- 2. 屏蔽窗口 / 极性未定 -> 不斩波 ---------------- */
    blanked = (pol == 0.0) || (now < t_blank_end);
    if (blanked)
    {
        hf_on  = 0.0;
        t_edge = now; /* 窗口结束后 ton 从零重新计时 */
    }
    /* ------------------- 3. 恒导通时间 + 过零开通状态机 ------------------ */
    else
    {
        /* 折算电流：正半周取 +i_L，负半周取 -i_L。
           只有 i_cond <= 0（本半周不能导通的体二极管已截止）才允许开通，
           否则开通斩波管会把 C1 经对管体二极管直接短路（炸机）。         */
        i_cond = (pol > 0.0) ? i_l : -i_l;

        if (hf_on > 0.5)
        {
            /* ---- 导通中：到点关断，或触发逐周期过流保护 ---- */
            if ((i_limit > 0.0) && (i_cond > i_limit))
            {
                hf_on  = 0.0;
                t_edge = now;
            }
            else if (now - t_edge >= ton)
            {
                hf_on  = 0.0;
                t_edge = now;
            }
        }
        else
        {
            /* ---- 关断中：等电感电流过零，并满足最小关断时间 ---- */
            if ((i_cond <= pfcmin(i_zero, 0.0)) && (now - t_edge >= toff_min))
            {
                hf_on  = 1.0;
                t_edge = now;
            }
        }
    }

    /* --------------------------- 4. 写回状态 ----------------------------- */
    st[ST_POLARITY] = pol;
    st[ST_HF_ON]    = hf_on;
    st[ST_T_EDGE]   = t_edge;
    st[ST_T_BLANK]  = t_blank_end;

    /* ---------------------------- 5. 输出 -------------------------------- */
    /* 工频管：屏蔽窗口内两只都关断（靠体二极管续流，电流已在衰减）*/
    p->Pwm_Hf_Hi = (hf_on > 0.5 && pol < 0.0) ? 1.0 : 0.0;
    p->Pwm_Hf_Lo = (hf_on > 0.5 && pol > 0.0) ? 1.0 : 0.0;
    p->Pwm_Lf_Hi = (!blanked && pol < 0.0) ? 1.0 : 0.0;
    p->Pwm_Lf_Lo = (!blanked && pol > 0.0) ? 1.0 : 0.0;

    p->Pol     = pol;
    p->Hf_On   = hf_on;
    p->I_Cond  = (pol > 0.0) ? i_l : ((pol < 0.0) ? -i_l : 0.0);
}
