#ifndef PFC_TCM_H
#define PFC_TCM_H

/*============================================================================
 * 图腾柱无桥 Boost PFC 的 TCM（三角电流模式）调制
 *----------------------------------------------------------------------------
 *  TCM = 恒定导通时间 + 电感电流过零后立即再次开通：
 *      1) 高频管每次固定导通 ton（默认 5 us），电感电流线性上升；
 *      2) 关断后电流经另一只高频管的体二极管续流，线性下降；
 *      3) 电流降到零（i_cond <= i_zero）的采样点立即再次开通，周而复始。
 *      => 电感电流呈三角波、谷底为零，平均电流自然跟随输入电压，功率因数近似 1。
 *
 *  工频管按输入电压极性翻转（每半个工频周期换一次）：
 *      v_ac > +v_hyst : PWM_Down 恒通，用 FETD2(下管) 斩波
 *      v_ac < -v_hyst : PWM_Up   恒通，用 FETD1(上管) 斩波
 *      |v_ac| < v_hyst: 保持上一次极性（滞环，防止过零点抖动）
 *  换向时两只工频管先同时关断 t_blank（默认 50 us），斩波同时暂停，
 *  等电感电流自然衰减到零后再以新极性重新起步，避免换流瞬间的反向电流冲击。
 *
 *  防直通：导通方向电流 i_cond = +I_L(正半周) / -I_L(负半周)，
 *  只有 i_cond <= 0（本半周不该导通的体二极管已截止）才允许开通斩波管，
 *  否则开通会把母线电容 C1 经对管体二极管直接短路。
 *============================================================================*/

typedef struct
{
    /* ---- 输入：每个采样周期由 main.c 刷新 ---- */
    double V_Ac; /* 交流电压瞬时值 [V] */
    double I_L;  /* 电感电流瞬时值 [A] */

    /* ---- 输出：四路门极 ---- */
    double Pwm_Hf_Hi; /* PWM1a   -> FETD1 高频上管 */
    double Pwm_Hf_Lo; /* PWM1b   -> FETD2 高频下管 */
    double Pwm_Lf_Hi; /* PWM_Up  -> FETD3 工频上管 */
    double Pwm_Lf_Lo; /* PWM_Down-> FETD4 工频下管 */

    /* ---- 内部量（调试用，正常运行时也可读）---- */
    double Pol;    /* 当前极性 -1 / 0 / +1 */
    double Hf_On;  /* 斩波管状态 0 / 1    */
    double I_Cond; /* 折算到导通方向的电感电流 [A] */
} PFC_TCM_REG;

/* 初始化寄存器与离散状态（inputs 未定义时调用） */
extern void PFC_TCM_Init(PFC_TCM_REG* p, double* st);

/* 参数合法性检查：返回 1 = 通过；0 = 失败，*err 指向错误信息 */
extern int PFC_TCM_CheckParam(const double* par, const char** err);

/* 每个采样周期调用一次：更新 p 的输出与 st 的状态 */
extern void PFC_TCM_Func(PFC_TCM_REG* p, const double* par, double* st, double t);

#endif /* PFC_TCM_H */
