#include "../00_Include/Includes.h"

/*============================================================================
 * 本文件是 PLECS 4.7 "DLL" 模块的入口，等价于 Simulink 里 S-Function 的
 * mdlInitializeSizes / mdlStart / mdlOutputs / mdlTerminate。
 * 算法本身在 02_Algorithm/PFC_TCM.c，这里只做端口搬运、参数检查和错误上报。
 *============================================================================*/

static PFC_TCM_REG g_pfc; /* 模块唯一的静态实例（单实例模型，无需区分多份） */

/*============================================================================
 * 1) 规模声明：仿真开始前告诉 PLECS 端口/状态/参数的数量
 *============================================================================*/
DLLEXPORT void plecsSetSizes(struct SimulationSizes* aSizes)
{
    aSizes->numInputs     = IN_WIDTH_GRID;
    aSizes->numOutputs    = DLL_OUT_NUM;
    aSizes->numStates     = DLL_STATE_NUM;
    aSizes->numParameters = SFUN_PARAM_NUM;
}

/*============================================================================
 * 2) 初始化：此时 inputs[] 内容未定义，只能清状态和输出
 *============================================================================*/
DLLEXPORT void plecsStart(struct SimulationState* aState)
{
    int k;

    PFC_TCM_Init(&g_pfc, aState->states);

    for (k = 0; k < DLL_OUT_NUM; ++k)
    {
        aState->outputs[k] = 0.0; /* 默认全部关断，安全起步 */
    }
    aState->errorMessage = 0;
}

/*============================================================================
 * 3) 每个采样周期调用一次：核心控制逻辑
 *============================================================================*/
DLLEXPORT void plecsOutput(struct SimulationState* aState)
{
    const char* err = 0;
    int         k;

    /* ---- 参数合法性检查（代价极低，放在这里最省事）---- */
    if (!PFC_TCM_CheckParam(aState->parameters, &err))
    {
        aState->errorMessage = err;
        for (k = 0; k < DLL_OUT_NUM; ++k)
        {
            aState->outputs[k] = 0.0;
        }
        return;
    }

    /* ---- 读输入 ---- */
    g_pfc.V_Ac = aState->inputs[GRID_IN_VAC];
    g_pfc.I_L  = aState->inputs[GRID_IN_IL];

    /* ---- 算法 ---- */
    PFC_TCM_Func(&g_pfc, aState->parameters, aState->states, aState->time);

    /* ---- 写输出 ---- */
    aState->outputs[PWM_OUT_HF_HI] = g_pfc.Pwm_Hf_Hi;
    aState->outputs[PWM_OUT_HF_LO] = g_pfc.Pwm_Hf_Lo;
    aState->outputs[PWM_OUT_LF_HI] = g_pfc.Pwm_Lf_Hi;
    aState->outputs[PWM_OUT_LF_LO] = g_pfc.Pwm_Lf_Lo;

#if PFC_TCM_DEBUG_OUTPUTS
    aState->outputs[4] = g_pfc.Pol;
    aState->outputs[5] = g_pfc.Hf_On;
    aState->outputs[6] = g_pfc.I_Cond;
#endif
}

/*============================================================================
 * 4) 仿真结束（可选）：这里没有需要释放的资源
 *============================================================================*/
DLLEXPORT void plecsTerminate(struct SimulationState* aState)
{
    (void)aState;
}
