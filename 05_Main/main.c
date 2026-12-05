/**
 * @file    main.c
 * @brief   PLECS DLL 块入口：尺寸声明 + 四个回调（四相交错 TCM）
 *
 * 编译：gcc -shared（见 .vscode/tasks.json）
 */
#include "Includes.h"

/** 算法寄存器（静态存储，等价于 Simulink S-Function 的 DWork） */
static PFC_TCM_REG g_pfc;

/* ============================================================
 *  1. plecsSetSizes —— 必须在仿真前告知 PLECS 端口宽度
 * ============================================================ */
DLLEXPORT void plecsSetSizes(struct SimulationSizes* aSizes)
{
    aSizes->numInputs     = IN_WIDTH_GRID;    /* 5  : Vs, Ia, Ib, Ic, Id */
    aSizes->numOutputs    = DLL_OUT_NUM;      /* 12 : 10 门极 + 总电流 + 极性 */
    aSizes->numStates     = DLL_STATE_NUM;    /* 14 */
    aSizes->numParameters = SFUN_PARAM_NUM;   /* 6  */
}

/* ============================================================
 *  2. plecsStart —— 仿真开始：初始化状态与输出
 *     注意：此刻 inputs 数组内容未定义，不得读取
 * ============================================================ */
DLLEXPORT void plecsStart(struct SimulationState* aState)
{
    int i;

    PFC_TCM_Init(&g_pfc, aState->states);

    for (i = 0; i < DLL_OUT_NUM; i++) {
        aState->outputs[i] = 0.0;
    }
}

/* ============================================================
 *  3. plecsOutput —— 每个采样周期调用一次
 * ============================================================ */
DLLEXPORT void plecsOutput(struct SimulationState* aState)
{
    const double* in  = aState->inputs;
    double*       out = aState->outputs;
    const char*   msg = 0;
    int           i;
    double        i_sum;

    /* ---- 参数合法性检查（代价极低，放在这里最省事） ---- */
    if (!PFC_TCM_CheckParam(aState->parameters, &msg)) {
        aState->errorMessage = msg;
        for (i = 0; i < DLL_OUT_NUM; i++) {
            out[i] = 0.0;
        }
        return;
    }

    /* ---- 读输入：[0]=Vs, [1..4]=各相电感电流 ---- */
    g_pfc.V_Ac = in[GRID_IN_VAC];
    for (i = 0; i < PFC_TCM_PHASE_NUM; i++) {
        g_pfc.I_L[i] = in[GRID_IN_IL1 + i];
    }

    /* ---- 算法 ---- */
    PFC_TCM_Func(&g_pfc, aState->parameters, aState->states, aState->time);

    /* ---- 写输出 ---- */
    for (i = 0; i < PFC_TCM_PHASE_NUM; i++) {
        out[PWM_OUT_HF_UP + i] = g_pfc.Pwm_Hf_Up[i];
        out[PWM_OUT_HF_LO + i] = g_pfc.Pwm_Hf_Lo[i];
    }
    out[PWM_OUT_LF_HI] = g_pfc.Pwm_Lf_Hi;
    out[PWM_OUT_LF_LO] = g_pfc.Pwm_Lf_Lo;

    /* 四相总电流：等于交流源电流（四相电感电流按 KCL 相加） */
    i_sum = 0.0;
    for (i = 0; i < PFC_TCM_PHASE_NUM; i++) {
        i_sum += g_pfc.I_L[i];
    }
    out[OUT_MEAS_SUM] = i_sum;      /* [10] 总电流 [A] */
    out[OUT_MEAS_POL] = g_pfc.Pol;  /* [11] 电网极性    */
}

/* ============================================================
 *  4. plecsTerminate —— 仿真结束（本控制器无需处理）
 * ============================================================ */
DLLEXPORT void plecsTerminate(struct SimulationState* aState)
{
    (void)aState;
}
