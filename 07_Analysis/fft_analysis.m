%% ========================================================================
%  四相交错图腾柱 PFC —— 波形、谐波/间谐波与 THD 分析（论文风格 2×3 图）
%
%  【数据】06_Sim_model/pfc_tcm_ac.csv
%          PLECS "To File" 导出，列顺序（带表头）：
%          Time, Vm1:Measured voltage(v_ac), DLL:11(i_ac 总电流),
%          ILa1..4:Measured current, Vm2:Measured voltage(v_C)
%
%  【输出】一个 2×3 图窗（默认不落盘，仅显示/供截图）：
%          (a) 电网电压 v_ac          (b) 四相总电流 i_ac
%          (c) 四个桥臂电感电流       (d) 母线电容电压 v_C
%          (e) i_ac  谐波/间谐波谱 + THD
%          (f) i_La1 谐波/间谐波谱 + THD
%
%  【标准依据】
%   GB/T 24337-2009《电能质量 公用电网间谐波》
%     · §5.2：间谐波测量的频率分辨率为 5 Hz，采样窗口宽度为 10 个工频周期。
%             50 Hz 时 10 个周期 = 0.2 s，而 1/0.2 s = 5 Hz，两者是同一件事
%             （附录 B.3 说明了"频率分辨率 × 时间分辨率 = 1"）。
%     · §3.6：间谐波 = 频率不等于基波整数倍的分量（含低于工频的次谐波）。
%     · 附录 B.2：谐波集 / 间谐波集（IEC 61000-4-7 的 group 概念）。
%   GB/T 14549-1993《电能质量 公用电网谐波》
%     · THD = 全部谐波分量方均根值 / 基波方均根值（传统定义，不含直流和间谐波）。
%
%  【本脚本算的两组 THD】（都在 5 Hz 谱线间隔的频谱上按"频带"求和）
%     组 1：0 次（直流）～ 50 次（2.5 kHz）内的全部谱线；
%     组 2：0 次（直流）～ 2000 次（100 kHz）内的全部谱线。
%   因为用的是"频带内所有谱线"，落在两根谐波谱线中间的间谐波也被计入 ——
%   这正是与老版本代码的区别：老代码只按 round(h*fLine/df)+1 去挑整数次
%   谐波那一条谱线，间谐波全被丢掉，算出来的其实是"只含整数次谐波的 THD"。
%   脚本同时给出 谐波 / 间谐波 / 直流 三项分解，方便单独考察。
%
%  【关于数据长度（重要）】
%   国标要求 10 个工频周期（0.2 s），而当前 CSV 只仿真了 0.1 s（5 个周期）。
%   脚本会自动检测：周期数不够时按"可用的整数周期"计算，并给出警告，
%   此时 df = 10 Hz，间谐波分辨率达不到 5 Hz。
%   要严格达标：把 PLECS 模型里的 TimeSpan 从 0.1 改成 0.4 左右（留出启动
%   暂态），脚本会自动取最后 10 个周期（0.2 s）做 5 Hz 分析，无需改代码。
%
%  【用法】cd 07_Analysis 后运行 fft_analysis；
%          分析其它文件：先执行 CSV_FILE = 'xxx.csv';，再运行本脚本；
%          导出 PNG    ：先执行 EXPORT_FIG = true;，再运行本脚本。
% ========================================================================

% clear 会把外部预设的 CSV_FILE / EXPORT_FIG 也清掉，所以用 clearvars -except
% 只清其它变量，保留这两个"开关"。（老版本用 clear，导致"先定义 CSV_FILE
% 再运行"的用法其实一直不生效。）
clearvars -except CSV_FILE EXPORT_FIG;
clc;
close all;

%% ---------------- 0. 参数 ----------------
if ~exist('CSV_FILE', 'var') || isempty(CSV_FILE)
    % fullfile 用当前系统的路径分隔符拼接；'..' 表示上一级目录
    % （06_Sim_model 与 07_Analysis 是同级目录）
    CSV_FILE = fullfile('..', '06_Sim_model', 'pfc_tcm_ac.csv');
end
if ~exist('EXPORT_FIG', 'var') || isempty(EXPORT_FIG)
    EXPORT_FIG = false;          % true 时把图窗另存为 PNG（论文投稿用）
end
csvFile = CSV_FILE;

fLine      = 50;      % 工频 [Hz]
nCyclePlot = 4;       % (a)~(d) 波形窗口：最后 4 个工频周期（80 ms）
nCycleFFT  = 10;      % 频谱窗口：10 个工频周期（200 ms）→ df = 5 Hz（GB/T 24337 §5.2）
hBand1     = 50;      % THD 组 1 上限：50 次谐波（2.5 kHz），含 0 次（直流）
hBand2     = 2000;    % THD 组 2 上限：2000 次谐波（100 kHz），含 0 次
fontName   = 'Times New Roman';

% 论文配色（低饱和，白底）
c1 = [0.000 0.447 0.741];   % 蓝
c2 = [0.850 0.325 0.098];   % 橙
c3 = [0.929 0.694 0.125];   % 黄
c4 = [0.494 0.184 0.556];   % 紫
cG = [0.25 0.25 0.25];      % 深灰

% 统一字体/刻度风格（强制白底黑字，不受 MATLAB 深色主题影响）
set(groot, 'defaultFigureColor', 'w');
set(groot, 'defaultAxesColor', 'w');
set(groot, 'defaultAxesXColor', 'k');
set(groot, 'defaultAxesYColor', 'k');
set(groot, 'defaultTextColor', 'k');
set(groot, 'defaultAxesGridColor', [0.45 0.45 0.45]);
set(groot, 'defaultAxesMinorGridColor', [0.75 0.75 0.75]);
set(groot, 'defaultAxesFontName', fontName);
set(groot, 'defaultTextFontName', fontName);
set(groot, 'defaultAxesFontSize', 9);
set(groot, 'defaultAxesTickDir', 'in');
set(groot, 'defaultAxesXMinorTick', 'on');
set(groot, 'defaultAxesYMinorTick', 'on');
set(groot, 'defaultAxesBox', 'on');
set(groot, 'defaultAxesLineWidth', 0.6);

%% ---------------- 1. 读数据（先解析表头，再按列名取数） ----------------
% 为什么不直接 readmatrix 然后按列号取？
%   PLECS "To File" 写出的列顺序 = 模型里观测点的添加顺序。模型一旦增删
%   观测点，列号就整体错位。按"列名"取数，模型改了也不用改脚本。
%   代价是要先把表头读出来解析，下面逐行注释用到的函数。

% ---- 1.1 文件存在性检查 ----
% isfile：判断给定路径是否是"已存在的文件"（不是文件夹），返回 true/false
if ~isfile(csvFile)
    error(['找不到数据文件：%s\n' ...
           '请先在 PLECS 里跑一次模型（To File 元件负责把波形写成 CSV），' ...
           '或者用 CSV_FILE 变量指定别的文件。'], csvFile);
end

% ---- 1.2 只读第一行（表头） ----
% CSV 有 150 MB 以上，没必要为了看列名把整个文件读进来，所以：
%   fopen 打开 → fgetl 读一行 → fclose 关闭。
fid = fopen(csvFile, 'r');      % 'r' = 只读文本模式；返回文件句柄（整数），失败为 -1
if fid < 0
    error('无法打开 %s（文件可能正被 PLECS / Excel 占用）', csvFile);
end
hdr = fgetl(fid);               % fgetl：读入一整行，去掉行尾换行符，返回 char 行向量
fclose(fid);                    % 用完立即关闭，避免文件句柄泄漏（Windows 下还会锁文件）

% 去掉 UTF-8 BOM（部分导出/Excel 另存会在文件开头加 U+FEFF，会让第一列名多一个看不见的字符）
if ~isempty(hdr) && double(hdr(1)) == 65279
    hdr(1) = [];
end

% ---- 1.3 把表头切成列名 ----
% 表头长这样（PLECS 的 WriteSignalNames = 2 会加双引号）：
%   "Time","Vm1:Measured voltage","DLL:11","ILa1:Measured current",...
names = strsplit(strtrim(hdr), ',');   % strtrim 去掉首尾空格；strsplit 按逗号切成 cell 元胞数组
names = regexprep(names, '"', '');     % regexprep 正则替换：把每个名字里的双引号删掉
names = strtrim(names);                % 去引号后可能残留空格，再修一次

% ---- 1.4 按关键字找列号 ----
% contains(元胞数组, 关键字, 'IgnoreCase', true)：
%   对每个元素做"是否包含该子串"的判断，返回同样长度的逻辑数组。
% find(逻辑数组, 1)：返回第一个 true 的下标（第几列）；找不到返回空 []。
pick = @(pat) find(contains(names, pat, 'IgnoreCase', true), 1);

iT  = pick('Time');    % 时间列
iV  = pick('Vm1');     % 电网电压（模型里 Vm1 测的是 v_ac）
iS  = pick('DLL');     % 四相总电流（DLL:11 即 i_ac）
iVc = pick('Vm2');     % 母线电容电压（Vm2 测的是 v_C）

iPh = zeros(1, 4);     % 预分配 4 个桥臂电流的列号，0 表示没找到
for k = 1:4
    ik = pick(sprintf('ILa%d', k));   % sprintf 拼出 'ILa1' ... 'ILa4'
    if ~isempty(ik)
        iPh(k) = ik;
    end
end

% 缺列检查：pick 找不到会返回 []，不能直接和 0 比较，要先 isempty
if isempty(iT) || isempty(iV) || isempty(iS) || isempty(iVc) || any(iPh == 0)
    error(['表头解析失败，请检查 CSV 是否来自当前模型。\n' ...
           '要求含 Time / Vm1 / DLL / Vm2 / ILa1..ILa4 这些列名' ...
           '（PLECS To File 需设置 WriteSignalNames = 2）。']);
end
fprintf('列识别   : t=%s | v_ac=%s | i_ac=%s | v_C=%s\n', ...
    names{iT}, names{iV}, names{iS}, names{iVc});

% ---- 1.5 读入数值矩阵 ----
% readmatrix：把文件解析成数值矩阵，自动跳过表头行、自动忽略空行。
%   'NumHeaderLines',1 : 第 1 行是表头，不要当成数据
%   'Delimiter',','    : 逗号分隔（.csv 也会自动识别，这里写明更保险）
% 返回 numel(t) × nCol 的 double 矩阵，本数据约 1e6 × 8（约 64 MB）。
M = readmatrix(csvFile, 'NumHeaderLines', 1, 'Delimiter', ',');

% M(:, 列号) 取整列；M(:, iPh) 取 4 列，得到一个 numel(t)×4 的矩阵
t    = M(:, iT) - M(1, iT);   % 时间归零：PLECS 的 StartTime 不一定是 0，减掉起点方便看
vAc  = M(:, iV);              % 电网电压 [V]
iSum = M(:, iS);              % 四相总电流 [A]
iArm = M(:, iPh);             % 4 个桥臂电感电流 [A]，numel(t) × 4
vCap = M(:, iVc);             % 母线电容电压 [V]

% ---- 1.6 采样参数 ----
% diff(t)：后一个点减前一个点，得到相邻采样间隔（长度少 1）。
% median(...) 取中位数而不是 mean：万一有个别丢点/重复时间戳，中位数不受
% 这些异常值影响，估出来的 dt 更稳。
dt = median(diff(t));
fs = 1/dt;

fprintf('文件     : %s\n', csvFile);
fprintf('数据     : %d 点, dt = %.4g s (fs = %.4g Hz), 记录时长 %.4g s\n', ...
    numel(t), dt, fs, t(end) - t(1));

%% ---------------- 2. 选取稳态分析窗口（整数个工频周期） ----------------
% 【为什么必须取整数个工频周期】
%   DFT 的谱线间隔 df = fs/N = 1/T（T 为窗长）。若窗内不是整数个周期，
%   50 Hz 分量就不落在谱线上，能量会"漏"到相邻谱线（频谱泄漏）：
%   谐波幅值被低估、间谐波被凭空放大，THD 完全不可信。
%   取整数个周期后，基波和各次谐波正好落在 k·50 Hz 的谱线上，不用加窗也不泄漏。
Tline = 1 / fLine;

% 数据里一共有多少个"完整"工频周期。
% 用 N*dt（采样点数 × 采样间隔）而不是 t(end)-t(1)：DFT 把 N 个点看成
% 一个长度 N*dt 的周期延拓窗，第 k 个点只代表 dt 的时长，末点不再产生新的
% 采样间隔。若写成 t(end)-t(1)，恰好 10 个周期的数据会被算成 9.999… 个周期。
% 末尾的 1e-6 是吸收浮点误差（0.09999999999999999*50 = 4.9999999999，
% 不加会被 floor 成 4）。
nCycleAvail = floor(numel(t) * dt * fLine + 1e-6);

% 国标要 10 个周期（5 Hz）；数据不够就退而求其次，用全部可用周期
nCycleUse = min(nCycleFFT, nCycleAvail);
Nfft      = round(nCycleUse * Tline / dt);    % 窗口采样点数（= 整数个周期）
Nfft      = min(Nfft, numel(t));

% 取"最后" Nfft 个点：仿真开头往往有启动暂态，末尾最接近稳态
slFFT = (numel(t) - Nfft + 1) : numel(t);

% 画波形用的窗口（4 个周期），同样取最后一段
Nplot = round(min(nCyclePlot, nCycleAvail) * Tline / dt);
Nplot = min(max(Nplot, 2), numel(t));
slPlot = (numel(t) - Nplot + 1) : numel(t);

tw   = t(slPlot) * 1e3;       % 转成 ms 画图（1e3 倍）
vW   = vAc(slPlot);
iW   = iSum(slPlot);
iAW  = iArm(slPlot, :);
vCW  = vCap(slPlot);

% 频谱真正用的数据（整周期窗口）
xSumFFT = iSum(slFFT);
xArmFFT = iArm(slFFT, 1);

df = fs / Nfft;               % 谱线间隔 = 1/T；10 个周期时正好 5 Hz
fprintf('频谱窗口 : %g 个工频周期 (%.1f ms), N = %d, df = %.2f Hz\n', ...
    nCycleUse, 1e3 * Nfft * dt, Nfft, df);

if nCycleUse < nCycleFFT
    warning('fft:shortWindow', ['数据只有 %d 个工频周期（%.1f ms），达不到 ' ...
        'GB/T 24337-2009 §5.2 要求的 10 个周期（200 ms / 5 Hz）。\n' ...
        '         本次按 df = %.2f Hz 计算，间谐波分辨率相应降低；\n' ...
        '         要严格按国标 5 Hz 测量，请把 PLECS 的 TimeSpan 改成 >= 0.4 s' ...
        '（留出启动暂态），脚本会自动取最后 10 个周期。'], ...
        nCycleAvail, 1e3 * Nfft * dt, df);
end

%% ---------------- 3. 频谱 + 两组 THD ----------------
% analyzeSpectrum 内部做的事（详见文件末尾的局部函数）：
%   1) 对整周期窗口做 FFT，换成单边幅值谱（直流不乘 2）；
%   2) 由 df 找出基波落在哪条谱线；
%   3) 在 [0, 50 次] 和 [0, 2000 次] 两个频带内，
%      把所有谱线（除基波那条）分成 谐波 / 间谐波 / 直流 三部分求方均根，
%      再除以基波方均根 —— 这就是"含间谐波的 THD"。
S1 = analyzeSpectrum(xSumFFT, fs, fLine, hBand1, hBand2);   % 总电流 i_ac
S2 = analyzeSpectrum(xArmFFT, fs, fLine, hBand1, hBand2);   % 第一桥臂 i_La1
df = S1.df;
I1 = S1.A(S1.k1);             % 基波幅值（峰值）[A]

if S1.hMax2 < hBand2
    fprintf('注意     : 组 2 上限被 Nyquist 限制，只算到 %d 次（%.1f kHz）\n', ...
        S1.hMax2, S1.hMax2 * fLine / 1e3);
end

%% ---------------- 4. 打印指标 ----------------
fprintf('\n============================ 分析结果 ============================\n');
printReport('i_ac（四相总电流）', S1, fLine);
printReport('i_La1（第一桥臂电流）', S2, fLine);

% ---- 4.1 功率与功率因数（用与频谱相同的整周期窗口，口径一致） ----
vWin = vAc(slFFT);
Vrms = sqrt(mean(vWin.^2));
Irms = sqrt(mean(xSumFFT.^2));
P    = mean(vWin .* xSumFFT);
Sva  = Vrms * Irms;                 % 视在功率
PF   = P / Sva;                     % 含纹波/间谐波的真实功率因数

% 基波因数 Kf1 = 基波电流有效值 / 总电流有效值（= 1/sqrt(1+全频带 THD^2)）
Kf1 = (I1 / sqrt(2)) / Irms;

% 位移因数 cos φ1：v_ac 与 i_ac 的基波谱线相位差（同一整周期窗口，无泄漏）
XF      = fft(xSumFFT);
VF      = fft(vWin);
cosPhi1 = cos(angle(VF(S1.k1)) - angle(XF(S1.k1)));

fprintf('\n--- 功率与功率因数 ---\n');
fprintf('  Vrms            : %8.2f V\n', Vrms);
fprintf('  Irms            : %8.2f A\n', Irms);
fprintf('  P / S           : %8.1f W / %8.1f VA\n', P, Sva);
fprintf('  PF (含纹波)     : %8.4f  (= Kf1 * cos φ1 * 电压畸变修正)\n', PF);
fprintf('  Kf1 (I1/Irms)   : %8.4f  (基波因数，含所有次谐波/间谐波)\n', Kf1);
fprintf('  cos φ1 (位移)   : %8.4f\n', cosPhi1);
fprintf('  母线电压        : %8.1f V (纹波 %5.1f V p-p)\n', ...
    mean(vCW), max(vCW) - min(vCW));
fprintf('==================================================================\n\n');

%% ---------------- 5. 绘图（2×3，白底） ----------------
fig = figure('Color', 'w', 'Units', 'centimeters', 'Position', [2 2 26 15.5]);
tl  = tiledlayout(fig, 2, 3, 'Padding', 'compact', 'TileSpacing', 'compact');

% (a) 电网电压 -----------------------------------------------------------
ax = nexttile(tl);
plot(tw, vW, 'Color', c1, 'LineWidth', 0.9);
styleAx(ax);
xlabel('Time (ms)');
ylabel('v_{ac} (V)');
title('(a) Grid voltage', 'FontWeight', 'bold');
xlim([tw(1) tw(end)]);

% (b) 四相总电流 ---------------------------------------------------------
ax = nexttile(tl);
plot(tw, iW, 'Color', c2, 'LineWidth', 0.8);
styleAx(ax);
xlabel('Time (ms)');
ylabel('i_{ac} (A)');
title('(b) Total input current', 'FontWeight', 'bold');
xlim([tw(1) tw(end)]);

% (c) 四个桥臂电流（在电压峰值处放大 ±200 us，看清交错） -------------------
ax = nexttile(tl);
CM = [c1; c2; c3; c4];
[~, iVpk] = max(vW);                              % 电压峰值所在采样点
i0 = max(1, iVpk - round(200e-6/dt));
i1 = min(Nplot, iVpk + round(200e-6/dt));
tz = tw(i0:i1);
hold(ax, 'on');
hLine = gobjects(1, 4);                           % 预创建 4 个线条句柄
for k = 1:4
    hLine(k) = plot(tz, iAW(i0:i1, k), 'LineWidth', 0.9, 'Color', CM(k, :));
end
hSum = plot(tz, iW(i0:i1), 'Color', [0.2 0.2 0.2], 'LineWidth', 0.9);
hold(ax, 'off');
styleAx(ax);
xlabel('Time (ms)');
ylabel('Current (A)');
title('(c) Arm currents (zoom at line peak)', 'FontWeight', 'bold');
lg = legend([hLine hSum], {'i_{La1}', 'i_{La2}', 'i_{La3}', 'i_{La4}', 'i_{ac}'}, ...
    'Location', 'southoutside', 'Orientation', 'horizontal', 'NumColumns', 3, ...
    'Box', 'off', 'FontSize', 6.5, 'TextColor', 'k');   % TextColor 必须显式给 black
xlim([tz(1) tz(end)]);

% (d) 母线电容电压 -------------------------------------------------------
ax = nexttile(tl);
plot(tw, vCW, 'Color', c4, 'LineWidth', 0.9);
styleAx(ax);
xlabel('Time (ms)');
ylabel('v_{C} (V)');
title('(d) Bus capacitor voltage', 'FontWeight', 'bold');
xlim([tw(1) tw(end)]);
text(0.03, 0.06, sprintf('mean %.1f V, ripple %.1f V_{pp}', ...
    mean(vCW), max(vCW) - min(vCW)), ...
    'Units', 'normalized', 'FontSize', 8, 'Color', cG);

% (e) i_ac：谐波（柱）+ 间谐波集（灰柱）------------------------------------
% 说明：标题只写一行，THD 数值用轴内文字标注——两行标题会把这块 axes 压矮，
%       导致同一排的 (d)(e)(f) 高度不一致。
ax = nexttile(tl);
drawSpectrumBars(ax, S1, hBand1, c1);
title(ax, '(e) i_{ac} spectrum', 'FontWeight', 'bold');
text(ax, 0.03, 0.975, {sprintf('THD_{0-50} = %.2f %%', S1.b1.thd), ...
                       sprintf('THD_{0-2000} = %.2f %%', S1.b2.thd), ...
                       sprintf('THD_{0-%d} = %.2f %%', S1.hExtra(1), S1.bExtra{1}.thd)}, ...
    'Units', 'normalized', 'FontSize', 6.3, 'VerticalAlignment', 'top', ...
    'BackgroundColor', 'w', 'Margin', 1);
drawLegendKey(ax, c1);

% (f) i_La1：谐波（柱）+ 间谐波集（灰柱）-----------------------------------
ax = nexttile(tl);
drawSpectrumBars(ax, S2, hBand1, c2);
title(ax, '(f) i_{La1} spectrum', 'FontWeight', 'bold');
text(ax, 0.03, 0.975, {sprintf('THD_{0-50} = %.2f %%', S2.b1.thd), ...
                       sprintf('THD_{0-2000} = %.2f %%', S2.b2.thd), ...
                       sprintf('THD_{0-%d} = %.2f %%', S2.hExtra(1), S2.bExtra{1}.thd)}, ...
    'Units', 'normalized', 'FontSize', 6.3, 'VerticalAlignment', 'top', ...
    'BackgroundColor', 'w', 'Margin', 1);
drawLegendKey(ax, c2);

title(tl, sprintf(['4-phase interleaved totem-pole PFC  —  ' ...
    'window: last %g line cycles (%.0f ms),  \\Deltaf = %.0f Hz  ' ...
    '[THD bands: 0–50th, 0–2000th, 0–20000th]'], ...
    nCycleUse, 1e3 * Nfft * dt, df), 'FontName', fontName, 'FontSize', 9);

if EXPORT_FIG
    outPng = 'fft_analysis.png';
    exportgraphics(fig, outPng, 'Resolution', 300);
    fprintf('已导出图片：%s\n', outPng);
end

%% ========================================================================
%                          局 部 函 数
% ========================================================================

function S = analyzeSpectrum(x, fs, fLine, hMax1, hMax2)
%ANALYZESPECTRUM  单边幅值谱 + 两组"含间谐波"的 THD
%
% 输入
%   x     ：整数个工频周期窗口内的采样（列向量）
%   fs    ：采样频率 [Hz]
%   fLine ：工频 [Hz]
%   hMax1 ：组 1 的最高谐波次数（含 0 次 = 直流）
%   hMax2 ：组 2 的最高谐波次数（含 0 次）
%
% 输出结构体 S
%   f, A      频率轴 [Hz] 与单边幅值谱（A(1) 为直流幅值）
%   df        谱线间隔 = fs/N = 1/T
%   k1        基波所在的谱线下标（MATLAB 从 1 开始计数）
%   Ah        各次谐波幅值，Ah(h+1) 对应 h 次（Ah(1) = 直流）
%   ihg       各"间谐波集"的方均根值，ihg(n) = (n-1) 次与 n 次谐波之间的谱线合成
%   hMax1/2   实际使用的最高次数（受 Nyquist 限制后）
%   b1, b2    两组频带的 THD 及分解，见 bandMetrics
%
% 关于幅值谱的换算
%   x 为实信号，fft 得到的是双边谱。单边幅值 A(k) = 2*|X(k)|/N，
%   这样正弦分量 x = A*sin(...) 的幅值就是 A。直流和 Nyquist 谱线只出现
%   一次，不乘 2。正弦幅值 A 对应的方均根是 A/sqrt(2)，所以后面求能量时
%   都要除以 2；直流的方均根就是幅值本身，不除 2。

x = x(:);                       % 统一成列向量，避免行/列不一致
N = numel(x);
df = fs / N;                    % 谱线间隔；N = 10 个周期时 = 5 Hz

X = fft(x);                     % 注意：不减去均值，因为要把 0 次（直流）也统计进去
k = (0:floor(N/2)).';           % 0,1,...,N/2（只取单边）
A = abs(X) * (2 / N);           % 双边 → 单边：乘 2/N
A(1) = abs(X(1)) / N;           % 直流谱线不乘 2
if mod(N, 2) == 0
    A(N/2 + 1) = abs(X(N/2 + 1)) / N;   % Nyquist 谱线也只出现一次，不乘 2
end
A = A(1:numel(k));
f = k * df;

% 基波谱线下标：round 把 fLine/df 取整（整数周期时正好是整数）
k1 = round(fLine / df) + 1;
if k1 > numel(A) || abs(f(k1) - fLine) > 0.25 * df
    error(['基波没有落在谱线上（df = %.4g Hz, fLine = %.4g Hz）。' ...
           '请检查频谱窗口是否为整数个工频周期。'], df, fLine);
end

% 组 2 的上限不能超过 Nyquist 频率，否则下标会越界
% （+1e-9 吸收浮点误差：fs 从 dt 反算出来可能略小于 1e4，导致 100 次被 floor 成 99）
% Nyquist 频率对应的最高谐波次数（用 round 而不是 floor：fs 由 dt 反算会有 1e-16 级误差，
% 本数据 fs = 2 MHz 时 20000 次正好是 Nyquist，floor 会把它压成 19999）
hAll  = round(min(0.5 * fs, (numel(A) - 1) * df) / fLine);
hMax2 = min(hMax2, hAll);
hMax1 = min(hMax1, hMax2);

% 0..hMax2 次谐波各自落在哪条谱线上（kh 是列向量，1-based 下标）
kh = round((0:hMax2).' * fLine / df) + 1;

% 给每条谱线打标记：true = 整数次谐波，false = 间谐波
% 注意：标记要一直打到 Nyquist（hAll），不能只打到 hMax2，
%       否则 4000/5000 次这些附加频带里的整数次谐波会被误判成间谐波。
khAll = round((0:hAll).' * fLine / df) + 1;
khAll = khAll(khAll <= numel(A));
isHarm = false(numel(A), 1);
isHarm(khAll) = true;

% 各次谐波幅值：Ah(h+1) 就是 h 次谐波幅值
Ah = A(kh);

% 间谐波集（IEC 61000-4-7 / GB/T 24337 附录 B.2.3）：
% 第 n 个间谐波集 = (n-1) 次与 n 次谐波之间的所有谱线（5 Hz 网格上正好 9 条）。
% 本脚本用 nCycleUse 个周期计算，df 可能是 5 也可能大于 5 Hz，
% 所以直接取"两条谐波谱线之间的全部谱线"，不写死 9 条。
ihg = zeros(hMax2, 1);
for n = 1:hMax2
    a = kh(n) + 1;              % (n-1) 次谐波右侧第一条谱线
    b = kh(n+1) - 1;            % n 次谐波左侧第一条谱线
    if b >= a
        ihg(n) = sqrt(sum(A(a:b).^2) / 2);   % 各谱线按正弦处理，能量除以 2
    end
end

S.f = f;  S.A = A;  S.df = df;  S.k1 = k1;
S.Ah = Ah;  S.ihg = ihg;
S.hMax1 = hMax1;  S.hMax2 = hMax2;  S.hAll = hAll;
S.b1 = bandMetrics(A, f, k1, isHarm, hMax1 * fLine);
S.b2 = bandMetrics(A, f, k1, isHarm, hMax2 * fLine);

% 附加频带：全带 = Nyquist（本数据 20000 次 = 1 MHz）。
% 为什么需要它：单相开关频率 53~242 kHz（1060~4840 次），四相交错后的主纹波
% 4f_sw = 212~968 kHz（4250~19360 次），2000 次（100 kHz）根本包不住开关纹波，
% 只有算到 Nyquist 才是"物理全带"的 THD。
hExtra = hAll;
S.hExtra = hExtra;
S.bExtra = cell(1, numel(hExtra));
for q = 1:numel(hExtra)
    S.bExtra{q} = bandMetrics(A, f, k1, isHarm, hExtra(q) * fLine);
end
end

% ------------------------------------------------------------------------
function B = bandMetrics(A, f, k1, isHarm, fMax)
%BANDMETRICS  在 [0, fMax] 频带内把谱线分成 直流/谐波/间谐波，算 THD
%
%   基波那条谱线要剔除；其余谱线按 isHarm 分成两类：
%     · 谐波   ：频率 = 整数倍工频（2 次及以上）
%     · 间谐波 ：两根谐波谱线之间的谱线（含 50 Hz 以下的次谐波）
%   直流单独算（它既不是谐波也不是间谐波）。
%
%   THD = sqrt( Σ非基波谱线方均根² ) / 基波方均根 × 100%
%   其中正弦分量方均根 = A/sqrt(2)，直流的方均根 = A。

m  = (f <= fMax);              % 频带上限（含 0 Hz）
mH = m & isHarm;  mH(1) = false;   % 谐波（排除直流那条谱线）
mI = m & ~isHarm; mI(1) = false;   % 间谐波
mH(k1) = false;  mI(k1) = false;   % 排除基波谱线
m(k1)  = false;

rmsF = A(k1) / sqrt(2);                 % 基波方均根
rmsH = sqrt(sum(A(mH).^2) / 2);         % 谐波合成方均根
rmsI = sqrt(sum(A(mI).^2) / 2);         % 间谐波合成方均根
rmsD = A(1) * m(1);                     % 直流方均根（频带含 0 Hz 时才计）

B.fMax = fMax;
B.thd  = 100 * sqrt(rmsD^2 + rmsH^2 + rmsI^2) / rmsF;
B.h    = 100 * rmsH / rmsF;
B.i    = 100 * rmsI / rmsF;
B.dc   = 100 * rmsD / rmsF;
B.rmsH = rmsH;
B.rmsI = rmsI;
end

% ------------------------------------------------------------------------
function printReport(name, S, fLine)
%PRINTREPORT  打印一个信号的 THD 指标
A1 = S.A(S.k1);
fprintf('\n--- %s ---\n', name);
fprintf('  基波            : %9.3f A (rms) / %9.3f A (峰值)\n', A1 / sqrt(2), A1);
fprintf('  直流 (0 次)     : %9.4f A = %.3f %%\n', S.A(1), S.b2.dc);
fprintf('  组 1 (0~%d 次) : THD = %6.2f %%   [谐波 %.2f | 间谐波 %.2f | 直流 %.2f]\n', ...
    S.hMax1, S.b1.thd, S.b1.h, S.b1.i, S.b1.dc);
fprintf('  组 2 (0~%d 次): THD = %6.2f %%   [谐波 %.2f | 间谐波 %.2f | 直流 %.2f]\n', ...
    S.hMax2, S.b2.thd, S.b2.h, S.b2.i, S.b2.dc);

% 附加频带：看开关纹波要算到第几次谐波才被真正包进来
for q = 1:numel(S.hExtra)
    if S.hExtra(q) >= S.hAll
        tag = sprintf('全带 (0~%d 次 = Nyquist)', S.hExtra(q));
    else
        tag = sprintf('附加 (0~%d 次, %g kHz)', S.hExtra(q), S.hExtra(q) * fLine / 1e3);
    end
    fprintf('  %s: THD = %6.2f %%   [谐波 %.2f | 间谐波 %.2f | 直流 %.2f]\n', ...
        tag, S.bExtra{q}.thd, S.bExtra{q}.h, S.bExtra{q}.i, S.bExtra{q}.dc);
end

% 传统 THD（只取整数次谐波，不含直流/间谐波），便于与老代码结果对照
kh1 = round((2:S.hMax1).' * fLine / S.df) + 1;
thdInt = 100 * sqrt(sum(S.A(kh1).^2)) / A1;
fprintf('  传统 THD (2~%d 次, 仅整数次) : %.2f %%\n', S.hMax1, thdInt);

% 组 1 频带内最大的几个间谐波分量
[fT, pT, oT] = topInterharmonics(S.A, S.f, S.k1, S.hMax1 * fLine, fLine, 3);
if ~isempty(fT)
    fprintf('  最大间谐波      : ');
    for q = 1:numel(fT)
        fprintf('%.1f Hz (%.2f 次) %.3f %%   ', fT(q), oT(q), pT(q));
    end
    fprintf('\n');
end
end

% ------------------------------------------------------------------------
function [fTop, pctTop, ordTop] = topInterharmonics(A, f, k1, fMax, fLine, nTop)
%TOPINTERHARMONICS  找出频带内幅值最大的几个间谐波分量
r  = f / fLine;
m  = (f > 0) & (f <= fMax) & (abs(r - round(r)) > 1e-6);   % 非整数次
m(1) = false;
idx = find(m);
if isempty(idx)
    fTop = []; pctTop = []; ordTop = [];
    return;
end
% 丢掉数值噪声底（< 1e-6 倍基波，即 0.0001%）：那些谱线是 FFT 舍入误差，
% 列出来只会显示成一串 0.000%，把真正关心的分量挤掉
idx = idx(A(idx) >= 1e-6 * A(k1));
if isempty(idx)
    fTop = []; pctTop = []; ordTop = [];
    return;
end
[~, s] = sort(A(idx), 'descend');
idx = idx(s(1:min(nTop, numel(idx))));
fTop   = f(idx);
ordTop = fTop / fLine;
pctTop = 100 * A(idx) / A(k1);     % 相对基波幅值（= 相对基波方均根）
end

% ------------------------------------------------------------------------
function drawSpectrumBars(ax, S, hMax1, col)
%DRAWSPECTRUMBARS  画 2..hMax1 次谐波柱 + 对应的间谐波集灰柱
%
% 两根柱一组（grouped bar）：
%   左侧彩柱 = 该次谐波的幅值（% 基波幅值）
%   右侧灰柱 = 该次与上次谐波之间的"间谐波集"合成值（% 基波方均根）
hSel = 2:min(hMax1, S.hMax1);
A1   = S.A(S.k1);

harmPct = 100 * S.Ah(hSel + 1) / A1;                    % 谐波幅值（% 基波）
ihPct   = 100 * S.ihg(hSel) / (A1 / sqrt(2));           % 间谐波集 rms（% 基波 rms）

hb = bar(ax, hSel, [harmPct(:), ihPct(:)], 'grouped', ...
    'EdgeColor', 'k', 'LineWidth', 0.3);
hb(1).FaceColor = col;
hb(2).FaceColor = [0.62 0.62 0.62];

styleAx(ax);
xlabel('Harmonic order');
ylabel('Amplitude (% of fund.)');
xlim(ax, [1.5, hSel(end) + 0.5]);
% 顶部留 55% 余量：给"THD 数值 + 图例"腾出干净的白区，柱子不会被文字压住
ylim(ax, [0, max(0.05, 1.55 * max([harmPct(:); ihPct(:)]))]);
end

% ------------------------------------------------------------------------
function drawLegendKey(ax, col)
%DRAWLEGENDKEY  在坐标轴右上角手绘两行图例
%
% 不用 legend 的原因：legend 会自动撑大行高、压住柱顶，且与两行标题叠加后
% 让这块 axes 比同排面板矮一截。手绘色块 + 文字可以精确控制位置和字号。
xs = 0.585;              % 色块左边界（归一化坐标）
w  = 0.045;  h = 0.035;  % 色块宽高
ys = [0.575, 0.465];     % 两行色块的下边界（放在 THD 文字框下方，避开柱顶）
lab = {'harmonic', 'interharm. group'};
c   = {col, [0.62 0.62 0.62]};

% rectangle 没有 Units 属性（永远按数据坐标画），所以先把归一化坐标换算过去
X  = ax.XLim;  Y = ax.YLim;
dx = diff(X);  dy = diff(Y);

for k = 1:2
    rectangle(ax, 'Position', [X(1) + xs * dx, Y(1) + ys(k) * dy, w * dx, h * dy], ...
        'FaceColor', c{k}, 'EdgeColor', 'k', 'LineWidth', 0.3);
    text(ax, xs + w + 0.025, ys(k) + h / 2, lab{k}, 'Units', 'normalized', ...
        'FontSize', 6.5, 'VerticalAlignment', 'middle');
end
end

% ------------------------------------------------------------------------
function styleAx(ax)
% 论文风格坐标轴：次网格、内向刻度、细线框
grid(ax, 'on');
grid(ax, 'minor');
ax.GridLineStyle  = ':';
ax.GridAlpha      = 0.18;
ax.MinorGridLineStyle = ':';
ax.MinorGridAlpha = 0.09;
ax.Layer          = 'top';
ax.Box            = 'on';
end
