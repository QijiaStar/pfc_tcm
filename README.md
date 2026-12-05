# PFC_LLC_OpenLoop — 图腾柱 PFC 的 TCM 控制 DLL

用 C 写控制算法、编译成 `pfc_tcm.dll`，由 PLECS 4.7 的 **DLL 模块**在模型里调用。
目录结构与 `D:\WorkSpace\powerland_module`（Simulink 版）保持一致：编号分模块、`05_Main` 放入口、
`06_Sim_model` 放编译产物（对应那边的 `main.mexw64`）。

---

## 1. 目录结构

| 目录 / 文件 | 作用 |
|---|---|
| `00_Include\` | `Includes.h` 全局包含入口；`DllHeader.h` 是 PLECS 的 DLL 接口头文件（已随工程携带，**编译不需要再配 -I**） |
| `02_Algorithm\` | 控制算法：`PFC_TCM.c/.h` — 恒导通时间 + 过零开通的 TCM 调制 |
| `05_Main\` | 模块入口：`main.c` 实现 `plecsSetSizes/plecsStart/plecsOutput/plecsTerminate`；`main.h` 定义端口、参数、状态索引 |
| `06_Sim_model\` | 仿真目录：`PFC_LLC_OpenLoop.plecs`（模型）+ `pfc_tcm.dll`（编译产物，类比 Simulink 的 `main.mexw64`） |
| `.vscode\tasks.json` | 编译任务（Ctrl+Shift+B），gcc 命令行就写在这里 |

DLL 与模型放在同一个文件夹里，是因为 DLL 块的 `Filename = pfc_tcm` 是**按模型所在目录**找文件的。

---

## 2. 编译

编译命令只存在于 `.vscode/tasks.json`，和 Simulink 版用 `mex.bat` 的方式一致：

- **Ctrl+Shift+B** → 默认任务 `build pfc_tcm.dll`，输出 `06_Sim_model/pfc_tcm.dll`。
- 调试版（多输出 3 路内部量）：任务 `build pfc_tcm.dll (debug)`。
- 成功标志：任务结束码 0，`06_Sim_model/pfc_tcm.dll` 时间戳刷新。

> 说明：gcc 必须是 **64 位**（与 PLECS 一致）。任务里把 `PATH` 收窄成
> `gcc 目录 + System32` —— 否则某些环境里 `cc1.exe` 会以 `0xC0000139`
> (STATUS_ENTRYPOINT_NOT_FOUND) 退出，gcc 一声不响地失败。
> 换编译器时改 `tasks.json` 里的 `command` 和 `PATH` 两项即可。
> 改完 `.c` 必须重新编译，DLL 不会自己更新。

---

## 3. PLECS 模型里的设置

DLL 块（库：`Control / Functions & Tables / DLL`）：

| 参数 | 值 |
|---|---|
| Filename | `pfc_tcm` |
| Sample time | `1e-7` （必须是求解器基本步长的整数倍，否则报 *not an integer multiple of the base step size*）|
| Output delay | `0` |
| Parameters | `[5e-6, 0, 10, 50e-6, 100, 0]` |

接线（输入 2 路 → 输出 4 路）：

```
Vs ─┐
    ├─ SignalMux(Width 2) ─→ Goto "Grid_Samplings" ─→ From ─→ [DLL] ─→ Goto "PWM_Signals"
Ia ─┘                                                                      │
                                                       ┌───────────────────┘
                                                       ▼
                              From ─→ SignalDemux(Width 4) ─→ PWM1a / PWM1b / PWM_Up / PWM_Down
```

模型侧必须同时满足：

| 项目 | 值 | 原因 |
|---|---|---|
| R1（负载） | `50` Ω | 20 Ω 时母线只能到 525 V < 742 V 峰值的输入电压，升压站不住 |
| C1 初始电压 | `750`~`800` V | 直接 0 起机，软充电电流会顶到几百 A |
| Solver / Max step | FixedStepDiscrete / `1e-7` | 与 DLL 的 Sample time 对齐 |

---

## 4. 端口与参数

**输入**（`Grid_Samplings`，宽度 2）

| # | 名称 | 单位 | 含义 |
|---|---|---|---|
| 0 | V_AC | V | 交流电压瞬时值（`Vm1` → `Goto Vs`）|
| 1 | I_L | A | 电感电流瞬时值（`ILa` → `Goto Ia`），正方向：由交流源经 La 流向桥臂中点 |

**输出**（`PWM_Signals`，宽度 4，1 = 导通）

| # | 名称 | 对应器件 |
|---|---|---|
| 0 | PWM1a | FETD1 高频上管 |
| 1 | PWM1b | FETD2 高频下管 |
| 2 | PWM_Up | FETD3 工频上管 |
| 3 | PWM_Down | FETD4 工频下管 |

**参数**（顺序固定，6 个）

| # | 名称 | 默认 | 说明 |
|---|---|---|---|
| 0 | ton | `5e-6` s | 恒定导通时间 |
| 1 | toff_min | `0` s | 最小关断时间（0 = 不限制）|
| 2 | v_hyst | `10` V | 工频极性滞环 |
| 3 | t_blank | `50e-6` s | 换向屏蔽窗口 |
| 4 | i_limit | `100` A | 逐周期峰值保护（≤0 关闭；只要大于峰值 78 A 就不会动作）|
| 5 | i_zero | `0` A | 开通门槛：`i_cond ≤ i_zero` 才允许开通（>0 会钳位到 0，防止反向直通）|

---

## 5. 算法要点

- **TCM**：每次固定导通 `ton`，关断后电流经对管体二极管续流下降，**降到 0 的采样点立即再开通**。
  电感电流呈三角波、谷底为零 ⇒ 平均电流 `i_avg = ton·v_ac/(2L)` 自然跟随输入电压，功率因数接近 1，
  峰值电流 `i_pk = ton·v_ac/L`，输入功率 `P_in = ton·V_rms²/(2L)`。
- **工频管**按输入电压符号翻转（带 `v_hyst` 滞环）；**换向时两只工频管先同时关断 `t_blank`**，
  斩波也暂停，等电流自然衰减到零再以新极性起步，避免换流瞬间的反向电流冲击。
- **防直通**：只有折算电流 `i_cond = +I_L（正半周）/ −I_L（负半周）≤ 0` 时才允许开通斩波管。
  若 `i_cond > 0` 时开通，母线电容会经对管体二极管短路。

---

## 6. 实测结果

PLECS 模型（`ton=5us, R1=50Ω, C1 750V, 1e-7` 步长）：母线 833 V，电感电流 ±78 A 正弦包络、
与电压同相，仿真无诊断报错。离线台架（`ton=5us, R1=50Ω`）逐项指标：

| 指标 | 实测 | 理论 |
|---|---|---|
| 输入功率 | 13888 W | 13781 W |
| 电感电流峰值 | 77.96 A | 74.2 A |
| 平均电流功率因数 | 0.9976 | ≈1 |
| 开关频率 | 18.2 ~ 190.5 kHz | ≤ 1/ton = 200 kHz |
| 直通 / 提前开通 | 0 / 0 | 0 |

---

## 7. 常见报错

| 现象 | 原因 / 处理 |
|---|---|
| `Sample time period ... not an integer multiple of the base step size` | DLL 的 Sample time 必须是 Max step 的整数倍，如 `1e-7` |
| `cannot open source file "DllHeader.h"` | 用本工程的 `00_Include\DllHeader.h`；`.vscode/c_cpp_properties.json` 已配好 |
| 仿真报找不到 DLL | `Filename` 只写 `pfc_tcm`（不带 `.dll`），且 DLL 在 `.plecs` 同目录 |
| 母线到不了 800 V、电流爆掉 | 负载太重或 C1 初值太低，见第 3 节 |
