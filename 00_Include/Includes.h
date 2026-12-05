#ifndef INCLUDES_H
#define INCLUDES_H

/*
 *  全局包含入口：所有模块都通过本文件拿到接口定义
 *  ---------------------------------------------------------------------------
 *  DllHeader.h 是 PLECS 的 DLL 接口头文件（已复制到本目录，编译时无需 -I）
 *  main.h      定义 PLECS 模块的端口、参数、状态索引
 *  PFC_TCM.h   图腾柱 PFC 的 TCM 调制算法
 */

#include "DllHeader.h"

#include "../05_Main/main.h"

#include "../02_Algorithm/PFC_TCM.h"

#endif /* INCLUDES_H */
