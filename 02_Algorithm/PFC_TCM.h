/**
 * @file    PFC_TCM.h
 * @brief   四相交错 TCM 图腾柱 PFC 控制算法对外接口
 */
#ifndef PFC_TCM_H
#define PFC_TCM_H

#include "../05_Main/main.h"

/**
 * @brief 算法寄存器（一次调用内的中间量，便于调试用示波器观察）
 */
typedef struct {
    double V_Ac;                                  /*!< 电网电压 [V]                */
    double I_L[PFC_TCM_PHASE_NUM];                /*!< 各相电感电流 [A]            */
    double Pwm_Hf_Up[PFC_TCM_PHASE_NUM];          /*!< 各相上管驱动                */
    double Pwm_Hf_Lo[PFC_TCM_PHASE_NUM];          /*!< 各相下管驱动                */
    double Pwm_Lf_Hi;                             /*!< 工频上管驱动                */
    double Pwm_Lf_Lo;                             /*!< 工频下管驱动                */
    double Pol;                                   /*!< 电网极性 +1/-1/0            */
    double Hf_On[PFC_TCM_PHASE_NUM];              /*!< 各相高频管导通标志          */
    double I_Cond;                                /*!< 主相折算电流 pol*I_L1 [A]   */
    double T_Master;                              /*!< 主相上一开关周期 [s]        */
    double T_Due[PFC_TCM_PHASE_NUM];              /*!< 各相计划开通时刻 [s]        */
} PFC_TCM_REG;

/** 初始化：清空寄存器与状态数组（plecsStart 调用，此时输入不可用） */
extern void PFC_TCM_Init(PFC_TCM_REG* p, double* st);

/** 参数合法性检查，失败时返回 0 并给出错误信息指针 */
extern int PFC_TCM_CheckParam(const double* par, const char** msg);

/**
 * @brief 单步控制：在时刻 t 计算四相驱动
 * @param p    寄存器
 * @param par  参数数组（见 main.h 的 PAR_xxx）
 * @param st   离散状态数组（见 main.h 的 ST_xxx）
 * @param t    当前仿真时刻 [s]
 */
extern void PFC_TCM_Func(PFC_TCM_REG* p, const double* par, double* st, double t);

#endif /* PFC_TCM_H */
