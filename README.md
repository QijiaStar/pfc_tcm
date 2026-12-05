# PFC_LLC_OpenLoop — 四相交错图腾柱 PFC 的 TCM 控制 DLL

用 C 写控制算法、编译成 `pfc_tcm.dll`，由 PLECS 4.7 的 **DLL 模块**在模型里调用。
四条升压臂（图腾柱）并联、按 TCM（三角电流模式）恒导通时间运行，相位互差 90° 交错。
目录结构与 `D:\WorkSpace\powerland_module`（Simulink 版）保持一致：编号分模块、`05_Main` 放入口、
`06_Sim_model` 放编译产物与模型（对应那边的 `main.mexw64` + `.slx`）。

---

## 1. 目录结构

| 目录 / 文件 | 作用 |
|---|---|
| `00_Include\` | `Includes.h` 全局包含入口；`DllHeader.h` 是 PLECS 的 DLL 接口头文件（已随工程携带） |
| `02_Algorithm\` | 控制算法：`PFC_TCM.c/.h` — 四相 TCM 调制 + 主从交错 |
| `05_Main\` | 模块入口：`main.c` 实现 `plecsSetSizes/plecsStart/plecsOutput`；`main.h` 定义端口、参数、状态索引 |
| `06_Sim_model\` | `PFC_LLC_OpenLoop.plecs`（四相模型）+ `pfc_tcm.dll` + 仿真导出的 `pfc_tcm_ac.csv` / `fft_thd_result.txt` |
| `07_Analysis\` | `main.m`（MATLAB FFT/THD 分析）、`fig_thd1.png`、`fig_thd2.png` |
| `.vscode\tasks.json` | 编译任务（Ctrl+Shift+B）、MATLAB 分析任务、打开模型任务 |

DLL 与模型放在同一个文件夹里，是因为 DLL 块的 `Filename = pfc_tcm` 是**按模型所在目录**找文件的。

---

## 2. 编译

- **Ctrl+Shift+B** → 默认任务 `build pfc_tcm.dll`，输出 `06_Sim_model/pfc_tcm.dll`。
- 成功标志：结束码 0，`pfc_tcm.dll` 时间戳刷新。
- 改完 `.c` 必须重新编译，DLL 不会自己更新。

> gcc 必须是 **64 位**（与 PLECS 一致）。任务里把 `PATH` 收窄成 `gcc 目录 + System32` ——
> 否则某些环境里 `cc1.exe` 会以 `0xC0000139`（STATUS_ENTRYPOINT_NOT_FOUND）静默失败。

---

## 3. PLECS 模型

DLL 块（库：`Control / Functions & Tables / DLL`）：

| 参数 | 值 |
|---|---|
| Filename | `pfc_tcm` |
| Sample time | `5e-8`（必须是 Max step 的整数倍）|
| Output delay | `0` |
| Parameters | `[1.25e-6, 0, 10, 50e-6, 120, 0]` |

接线（输入 5 路 → 输出 12 路）：

```
Vs,Ia,Ib,Ic,Id ─→ SignalMux(Width 5) ─→ Goto "Grid_Sampling" ─→ From ─→ [DLL]
                                                                              │
   ┌──────────────────────────────────────────────────────────────────────────┘
   ▼ Goto "PWM_Signals" ─→ From ─→ SignalDemux(Width 12)
   ├─ 通道 0..3  → PWM_a1 / PWM_b1 / PWM_c1 / PWM_d1   （四相上管 FETD1_k）
   ├─ 通道 4..7  → PWM_a2 / PWM_b2 / PWM_c2 / PWM_d2   （四相下管 FETD2_k）
   ├─ 通道 8     → PWM_Up                    （工频上管 FETD3）
   ├─ 通道 9     → PWM_Down                  （工频下管 FETD4）
   ├─ 通道 10    → 四相总电流（= 交流源电流），内部量，可选
   └─ 通道 11    → 电网极性，内部量，可选
```

桥臂 a/b/c/d 对应模型里的 `La1..La4`、`ILa1..ILa4`、`FETD1_1..4`（上管）、`FETD2_1..4`（下管）；
每臂电流标签 `Ia/Ib/Ic/Id`，上下管门极标签 `PWM_x1 / PWM_x2`（x = a/b/c/d）。

记录用 `To File` 块（库 `System`）：`Filename = pfc_tcm_ac`、`File type = csv`、
`Write signal names = 1`、`Sample time = 1e-6`，输入接 `[Vs, 总电流, Ia..Id]`（Width 6 的 Mux）。

模型侧必须满足：

| 项目 | 值 | 原因 |
|---|---|---|
| R1（负载） | `50` Ω | 母线 833 V，总功率 13.8 kW |
| C1 | `3000` µF，初始 `800` V | 0 起机软充电流会顶到几百 A |
| 每相电感 | `50` µH | 每相 `ton=1.25 µs` ⇒ 每相峰值 18.55 A、四相合计 74.2 A |
| Solver / Max step | FixedStepDiscrete / `5e-8` | 与 DLL 的 Sample time 对齐 |

---

## 4. 端口与参数

**输入**（`Grid_Sampling`，宽度 5）

| # | 名称 | 单位 | 含义 |
|---|---|---|---|
| 0 | V_AC | V | 交流电压瞬时值（`Vm1` → `Goto Vs`）|
| 1..4 | Ia / Ib / Ic / Id | A | 四相电感电流（`ILa_k` → `Goto Ia/Ib/Ic/Id`），正方向：由交流源经 La 流向桥臂中点 |

**输出**（`PWM_Signals`，宽度 12，1 = 导通）

| # | 名称 | 对应器件 |
|---|---|---|
| 0..3 | PWM_a1 / PWM_b1 / PWM_c1 / PWM_d1 | 各相高频上管 FETD1_k |
| 4..7 | PWM_a2 / PWM_b2 / PWM_c2 / PWM_d2 | 各相高频下管 FETD2_k |
| 8 / 9 | PWM_Up / PWM_Down | 工频上/下管 FETD3 / FETD4 |
| 10 | I_SUM | 四相总电流（= 交流源电流），用于导出/观测 |
| 11 | POL | 电网极性（+1 / −1），调试用 |

**参数**（顺序固定，6 个）

| # | 名称 | 默认 | 说明 |
|---|---|---|---|
| 0 | ton | `1.25e-6` s | 每相恒定导通时间（四相合计等效 5 µs）|
| 1 | toff_min | `0` s | 最小关断时间（0 = 不限制）|
| 2 | v_hyst | `10` V | 工频极性滞环 |
| 3 | t_blank | `50e-6` s | 极性翻转时的换向屏蔽窗口 |
| 4 | i_limit | `120` A | 逐周期峰值保护（只作用在主相）|
| 5 | i_zero | `0` A | 开通门槛，`i_cond ≤ i_zero` 才允许开通 |

---

## 5. 算法要点

**单相 TCM（每相都一样）**：固定导通 `ton` 后关断，电流经对侧体二极管续流下降，降到 0 的采样点立即再开通。
于是 `i_pk = ton·v_ac/L`、`i_avg = ton·v_ac/(2L)`，平均电流自然跟随输入电压 ⇒ 功率因数接近 1，
四相合计 `P_in = 4·ton·V_rms²/(2L)`。

**四相交错（主从 + 相锁环，参考 Huber 2008）**：

- 相 1 为主相，由自己的过零检测自由运行，并测出上一开关周期 `T`。
- 从相 `k` 在**主相开通时刻 + (k/N)·T** 被排程开通（排程只在主相开通那一拍重算）。
- 从相关断必须满足 `i_cond_k ≤ i_zero`（本相电流已到零），否则顺延——防止进入 CCM 造成电流失控。
- 相锁环（PLL）修正从相导通时间 `trim_k`：用「从相上一次开通沿 − 主相开通沿」与目标相位 `(k/N)·T` 的误差，
  `trim_k -= 0.25·e`（限幅 ±3%·ton），把四相锁在 90°。

**工频管**按输入电压符号翻转（带 `v_hyst` 滞环）；换向时两只工频管先同时关断 `t_blank`，斩波暂停。

**防直通**：只有折算电流 `i_cond = +I_L（正半周）/ −I_L（负半周）≤ i_zero` 时才允许开通斩波管，
否则母线电容会经对侧体二极管短路。

---

## 6. 实测结果

**PLECS 模型 + MATLAB 复算**（`ton=1.25us, R1=50Ω, Ts=50ns`）：

| 指标 | 实测 | 理论 |
|---|---|---|
| 输入功率 | 13656 W | 13781 W |
| 单相电流峰值 | 19.30 A | 18.55 A |
| 四相开通瞬间电流 | 全部 0.00 A | 0（严格 TCM）|
| 母线电压 | 834 V | 833 V |
| 交错相位 | 90°（PLL trim 收敛 −7 / −38 / −38 ns）| 90° |

**PLECS 模型**（`06_Sim_model/PFC_LLC_OpenLoop.plecs`，0.1 s / 5e-8 步长，9.2 s 跑完，无诊断）+
**MATLAB FFT**（`07_Analysis/main.m`，窗口取最后 4 个工频周期）：

| 指标 | 数值 |
|---|---|
| `Vrms` / `Irms` | 525.00 V / 26.01 A |
| 有功 / 视在功率 | 13614 W / 13656 VA |
| **PF（含纹波）** | **0.9970** |
| PF（基波） | 1.0000 |
| **THD（2~40 次，2 kHz）** | **0.57 %** |
| **THD（2~200 次，10 kHz）** | **1.26 %** |
| 单相电感电流 THD（2~200 次）| 1.40 % |
| 总电流纹波 rms | 4.09 A（基波 25.93 A，15.8 %）|
| 单相纹波 rms | 5.46 A（基波 6.48 A，84.2 %）|
| **交错后相对纹波改善** | **5.34 倍** |

图：`07_Analysis/fig_thd1.png`（稳态波形 / 1~40 次频谱 / 累计 THD）、
`07_Analysis/fig_thd2.png`（工频峰值处四相与总电流细节 / 20~300 kHz 频谱对比）。

---

## 7. 跑仿真的完整流程

1. **编译**：Ctrl+Shift+B → `06_Sim_model/pfc_tcm.dll`。
2. **PLECS**：打开 `06_Sim_model/PFC_LLC_OpenLoop.plecs` → `Simulation → Start`（0.1 s，约 10 s）。
   跑完 `06_Sim_model/pfc_tcm_ac.csv` 生成（100001 行 × 7 列：`t, v_ac, i_ac, i_La1..i_La4`，无表头）。
3. **MATLAB**：任务 `THD analysis (MATLAB)`，或命令行
   `matlab -batch "main"`（工作目录 `07_Analysis`）→ 输出指标 + 两张图 + `fft_thd_result.txt`。

---

## 8. 常见报错

| 现象 | 原因 / 处理 |
|---|---|
| `Sample time period ... not an integer multiple of the base step size` | DLL 的 Sample time 必须是 Max step 的整数倍，如 `5e-8` |
| `cannot open source file "DllHeader.h"` | 用本工程的 `00_Include\DllHeader.h`；`.vscode/c_cpp_properties.json` 已配好 |
| 仿真报找不到 DLL | `Filename` 只写 `pfc_tcm`（不带 `.dll`），且 DLL 在 `.plecs` 同目录 |
| 母线到不了 800 V、电流爆掉 | 负载太重或 C1 初值太低，见第 3 节 |
| 四相电流"粘"在一起（不交错） | 从相被提前开通（残流未到零）⇒ 固件里已用 `i_cond_k ≤ i_zero` + PLL 限制 |
