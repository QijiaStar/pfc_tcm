#ifndef MAIN_H
#define MAIN_H

/*============================================================================
 * PFC + LLC 单元模块的 PLECS "DLL" 模块端口定义
 * 端口的宽度必须与 PLECS 模型中 SignalMux / SignalDemux 的连线宽度一一对应
 *----------------------------------------------------------------------------
 *  输入端口 0  宽度 2   Grid_Samplings = [V_AC, I_L]
 *                       V_AC 交流输入电压瞬时值 [V]     <- From(Vs) / Vm1
 *                       I_L  电感电流瞬时值     [A]     <- From(Ia) / ILa
 *                       正方向：由交流源经 La 流向桥臂中点
 *
 *  输出端口 0  宽度 4   PWM_Signals = [PWM1a, PWM1b, PWM_Up, PWM_Down]
 *                       PWM1a   -> FETD1  高频上管
 *                       PWM1b   -> FETD2  高频下管
 *                       PWM_Up  -> FETD3  工频上管
 *                       PWM_Down-> FETD4  工频下管
 *                       (1 = 导通, 0 = 关断)
 *============================================================================*/

/* 输入端口 */
#define IN_PORT_GRID (0) /* 电网采样: [V_AC, I_L] */
#define IN_PORT_NUM  (1)

#define IN_WIDTH_GRID (2)

/* 输入分量下标 */
#define GRID_IN_VAC (0) /* 交流电压 [V]  */
#define GRID_IN_IL  (1) /* 电感电流 [A]  */

/* 输出端口 */
#define OUT_PORT_PWM (0) /* 四路 PWM */
#define OUT_PORT_NUM (1)

#define OUT_WIDTH_PWM (4)

/* 输出分量下标 */
#define PWM_OUT_HF_HI (0) /* PWM1a   -> FETD1 高频上管 */
#define PWM_OUT_HF_LO (1) /* PWM1b   -> FETD2 高频下管 */
#define PWM_OUT_LF_HI (2) /* PWM_Up  -> FETD3 工频上管 */
#define PWM_OUT_LF_LO (3) /* PWM_Down-> FETD4 工频下管 */

/*---------------------------------------------------------------------------
 * 参数（PLECS 模块 Parameters 数组，顺序固定，6 个）
 *   0  ton       [s]  恒定导通时间                      默认 5e-6
 *   1  toff_min  [s]  最小关断时间（限制最高开关频率）   默认 0     (0 = 不限制)
 *   2  v_hyst    [V]  工频极性滞环阈值                  默认 10
 *   3  t_blank   [s]  换向屏蔽窗口                      默认 50e-6
 *   4  i_limit   [A]  逐周期电流峰值保护                默认 120   (<=0 = 关闭)
 *   5  i_zero    [A]  开通电流门槛 i_cond <= i_zero      默认 0
 *                    0  = 过零即开通（最常用）
 *                    <0 = 允许少量反向电流后再开通（真实 ZVS 裕量做法）
 *                    >0 = 会破坏 ZCS 保护，程序内部钳位到 0
 *---------------------------------------------------------------------------*/
#define PAR_TON      (0)
#define PAR_TOFF_MIN (1)
#define PAR_V_HYST   (2)
#define PAR_T_BLANK  (3)
#define PAR_I_LIMIT  (4)
#define PAR_I_ZERO   (5)
#define SFUN_PARAM_NUM (6)

/*---------------------------------------------------------------------------
 * 离散状态（由 PLECS 保存，跨采样周期保持）
 *---------------------------------------------------------------------------*/
#define ST_POLARITY (0) /* 当前极性: -1 / 0 / +1        */
#define ST_HF_ON    (1) /* 斩波管当前是否导通: 0 / 1    */
#define ST_T_EDGE   (2) /* 最近一次斩波管开关沿时刻 [s] */
#define ST_T_BLANK  (3) /* 换向屏蔽窗口结束时刻 [s]     */
#define DLL_STATE_NUM (4)

/*---------------------------------------------------------------------------
 * 调试版：编译时加 -DPFC_TCM_DEBUG_OUTPUTS=1，输出 7 路
 * outputs[4..6] = 极性 / 斩波状态 / i_cond，可直接用示波器观察
 *---------------------------------------------------------------------------*/
#ifndef PFC_TCM_DEBUG_OUTPUTS
#define PFC_TCM_DEBUG_OUTPUTS (0)
#endif

#if PFC_TCM_DEBUG_OUTPUTS
#define DLL_OUT_NUM (7)
#else
#define DLL_OUT_NUM (OUT_WIDTH_PWM)
#endif

#endif /* MAIN_H */
