/**
 * @file    main.h
 * @brief   PLECS DLL 块的端口 / 参数 / 状态索引定义（四相交错 TCM 图腾柱 PFC）
 *
 * 模型侧（四相，桥臂 a/b/c/d）：
 *   - 输入 1 路宽度 5 的向量： [0] 电网电压 Vs  [1..4] 各相电感电流 Ia/Ib/Ic/Id
 *   - 输出 1 路宽度 12 的向量：
 *       [0..3] 各相上管 PWM_a1/PWM_b1/PWM_c1/PWM_d1 (FETD1_1..FETD1_4)
 *       [4..7] 各相下管 PWM_a2/PWM_b2/PWM_c2/PWM_d2 (FETD2_1..FETD2_4)
 *       [8]    工频上管 PWM_Up   (FETD3)
 *       [9]    工频下管 PWM_Down (FETD4)
 *       [10]   四相总电流 = 交流源电流 Ia_sum [A]（供 To File / Scope）
 *       [11]   电网极性 Pol (+1/-1/0)
 *   - 参数 6 个、状态 14 个
 *
 * 交错方式（Huber 2008, "Open-Loop Control Methods for Interleaved
 * DCM/CCM Boundary Boost PFC Converters"）：主从式开环同步 + 各相独立过零。
 *   - 主相 = 相 1，做真正的 TCM（过零开通 + 恒导通 ton）；
 *   - 从相 k (k=2..4) 在主相开通后 k/4 个“主相上一开关周期”的相位时刻开通，
 *     但必须等**本相**电流过零才真正开通（每相各一个电流传感器）。
 *     这正是论文中唯一被证明稳定的开环方案
 *     （slave 同步到 master 的**开通**时刻、各相电流模式控制）。
 *   - 每相独立过零可避免“用上一周期估算相位”的误差导致从相带电流开通。
 */
#ifndef MAIN_H
#define MAIN_H

/* ---------------- 相数 ---------------- */
#define PFC_TCM_PHASE_NUM       4       /* 并联图腾柱相数 */

/* ---------------- 输入端口 ---------------- */
#define IN_PORT_GRID            0
#define IN_PORT_NUM             1
#define IN_WIDTH_GRID           (1 + PFC_TCM_PHASE_NUM)         /* 5 */

#define GRID_IN_VAC             0       /* 电网电压 [V] */
#define GRID_IN_IL1             1       /* 相 1 电感电流 [A] */
#define GRID_IN_IL              1       /* 兼容旧名：主相电感电流 */

/* ---------------- 输出端口 ---------------- */
#define OUT_PORT_PWM            0
#define OUT_PORT_NUM            1
#define OUT_WIDTH_PWM           (2 * PFC_TCM_PHASE_NUM + 2)   /* 10 : 门极 */

#define PWM_OUT_HF_UP           0       /* 0 .. 3  : 各相上管 */
#define PWM_OUT_HF_LO           PFC_TCM_PHASE_NUM             /* 4 .. 7  : 各相下管 */
#define PWM_OUT_LF_HI           (2 * PFC_TCM_PHASE_NUM)       /* 8       : 工频上管 */
#define PWM_OUT_LF_LO           (2 * PFC_TCM_PHASE_NUM + 1)   /* 9       : 工频下管 */

/* 测量通道：供模型里的 To File / Scope 使用 */
#define OUT_MEAS_SUM            OUT_WIDTH_PWM                 /* 10 : 四相总电流 = 交流源电流 [A] */
#define OUT_MEAS_POL            (OUT_WIDTH_PWM + 1)           /* 11 : 电网极性 +1/-1/0 */
#define DLL_OUT_NUM             (OUT_WIDTH_PWM + 2)           /* 12 */

/* ---------------- 参数 ---------------- */
#define PAR_TON                 0       /* 高频管恒导通时间 [s] */
#define PAR_TOFF_MIN            1       /* 最小关断时间 [s] */
#define PAR_V_HYST              2       /* 极性判断滞环 [V] */
#define PAR_T_BLANK             3       /* 极性翻转屏蔽时间 [s] */
#define PAR_I_LIMIT             4       /* 逐周期峰值限流 [A] */
#define PAR_I_ZERO              5       /* 过零阈值 [A]（>0 会被钳位成 0） */
#define SFUN_PARAM_NUM          6

/* ---------------- 状态 ---------------- */
#define ST_POLARITY             0       /* 电网极性 +1/-1/0 */
#define ST_HF_ON                1       /* 主相高频管当前是否导通 */
#define ST_T_EDGE               2       /* 主相最近一次开关沿时刻 */
#define ST_T_BLANK              3       /* 屏蔽窗口结束时刻 */
#define ST_T_ON_PREV            4       /* 主相上一次开通时刻 */

#define ST_S_ON                 (5)                             /* 从相导通标志 0..N-2 */
#define ST_S_EDGE               (ST_S_ON  + PFC_TCM_PHASE_NUM - 1)
#define ST_S_DUE                (ST_S_EDGE + PFC_TCM_PHASE_NUM - 1)
#define ST_S_TRIM               (ST_S_DUE  + PFC_TCM_PHASE_NUM - 1)   /* 从相导通时间修正（相锁环） */
#define ST_T_MASTER             (ST_S_TRIM + PFC_TCM_PHASE_NUM - 1)   /* 主相周期估计（交错用） */
#define DLL_STATE_NUM           (ST_T_MASTER + 1)

/* ---------------- 调试输出 ---------------- */
/* 输出向量固定为 12 路（10 门极 + 总电流 + 极性），
 * 不再需要条件编译；如需更多内部量，直接在 OUT_MEAS_* 后面继续追加。 */

#endif /* MAIN_H */
