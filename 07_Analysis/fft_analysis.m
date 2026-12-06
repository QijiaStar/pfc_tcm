%% ========================================================================
%  四相交错图腾柱 PFC —— 波形与 THD 分析（论文风格 2x3 图）
%
%  数据：06_Sim_model/pfc_tcm_ac.csv
%        PLECS 的 To File 导出，列顺序（带表头）：
%        Time, Vm1:Measured voltage(v_ac), DLL:11(i_ac 总电流),
%        ILa1..4:Measured current, Vm2:Measured voltage(v_C)
%  输出：一个 2x3 图窗（不落盘，仅显示/供截图）
%        (a) 电网电压 v_ac   (b) 四相总电流 i_ac   (c) 四个桥臂电感电流
%        (d) 母线电容电压 v_C (e) i_ac 谐波/THD    (f) 第一桥臂电流谐波/THD
%  用法：cd 07_Analysis，运行 fft_analysis（或 main）
% ========================================================================
clear; clc; close all;

%% ---------------- 0. 参数 ----------------
% 数据文件：默认读 pfc_tcm_ac.csv；想分析别的数据先在工作区定义 CSV_FILE 再运行本脚本
if ~exist('CSV_FILE', 'var')
    CSV_FILE = fullfile('..', '06_Sim_model', 'pfc_tcm_ac.csv');
end
csvFile = CSV_FILE;
fLine   = 50;            % 工频 [Hz]
nCycle  = 4;             % 画图/分析窗口 = 最后 4 个工频周期
nHarmLF = 40;            % 谐波柱状图与低频 THD 统计到 40 次（2 kHz）
nHarmHF = 200;           % 宽带 THD 统计到 200 次（10 kHz）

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
set(groot, 'defaultAxesFontName', 'Times New Roman');
set(groot, 'defaultTextFontName', 'Times New Roman');
set(groot, 'defaultAxesFontSize', 9);
set(groot, 'defaultAxesTickDir', 'in');
set(groot, 'defaultAxesXMinorTick', 'on');
set(groot, 'defaultAxesYMinorTick', 'on');
set(groot, 'defaultAxesBox', 'on');
set(groot, 'defaultAxesLineWidth', 0.6);

%% ---------------- 1. 读数据（按表头定位列，避免列序变化出错） ----------------
if ~isfile(csvFile)
    error('找不到 %s，请先在 PLECS 里跑一次模型。', csvFile);
end
fid = fopen(csvFile, 'r');
hdr = fgetl(fid);  fclose(fid);
names = regexprep(strsplit(strtrim(hdr), ','), '"', '');
pick = @(pat) find(contains(names, pat, 'IgnoreCase', true), 1);

iT   = pick('Time');
iV   = pick('Vm1');
iS   = pick('DLL');
iVc  = pick('Vm2');
iPh  = zeros(1, 4);
for k = 1:4
    iPh(k) = pick(sprintf('ILa%d', k));
end
if any([iT iV iS iVc iPh] == 0)
    error('表头解析失败，请检查 CSV 是否来自当前模型（To File / WriteSignalNames = 2）。');
end

M = readmatrix(csvFile, 'NumHeaderLines', 1);
t   = M(:, iT) - M(1, iT);
vAc = M(:, iV);
iSum = M(:, iS);
iArm = M(:, iPh);
vCap = M(:, iVc);

dt = median(diff(t));
fs = 1/dt;
fprintf('文件 : %s\n', csvFile);
fprintf('数据 : %d 点, dt = %.3g s (fs = %.4g Hz), 时长 %.4g s\n', numel(t), dt, fs, t(end));

%% ---------------- 2. 取稳态窗口（整数个工频周期） ----------------
Tline = 1/fLine;
tWin  = t(end) - nCycle*Tline;
idx   = find(t >= tWin, 1, 'first');
Nper  = round(nCycle*Tline/dt);
if idx + Nper - 1 > numel(t)
    Nper = numel(t) - idx + 1;
end
sl   = idx:idx+Nper-1;
tw   = t(sl)*1e3;                       % ms
vW   = vAc(sl);
iW   = iSum(sl);
iAW  = iArm(sl, :);
vCW  = vCap(sl);
N    = numel(sl);
Tw   = N*dt;
fprintf('窗口 : %.4g s (%.1f 个工频周期), %d 点\n', Tw, Tw/Tline, N);

%% ---------------- 3. FFT / THD ----------------
df = fs / N;
fr = (0:N-1)' * df;

fftAmp = @(x) abs(fft(x - mean(x)) / N * 2);     % 单边幅值（整数周期最准）

% 3.1 i_ac（总电流）
Ysum  = fftAmp(iW);
I1sum = abs(Ysum(round(fLine/df) + 1));
hOrd  = 1:nHarmHF;
IsumH = zeros(1, nHarmHF);
for h = hOrd
    kk = round(h*fLine/df) + 1;
    if kk <= numel(Ysum)
        IsumH(h) = Ysum(kk);
    end
end
thdSumLF = sqrt(sum(IsumH(2:nHarmLF).^2)) / I1sum * 100;
thdSumHF = sqrt(sum(IsumH(2:nHarmHF).^2)) / I1sum * 100;

% 3.2 第一桥臂电流
Yarm  = fftAmp(iAW(:, 1));
I1arm = abs(Yarm(round(fLine/df) + 1));
IarmH = zeros(1, nHarmHF);
for h = hOrd
    kk = round(h*fLine/df) + 1;
    if kk <= numel(Yarm)
        IarmH(h) = Yarm(kk);
    end
end
thdArmLF = sqrt(sum(IarmH(2:nHarmLF).^2)) / I1arm * 100;
thdArmHF = sqrt(sum(IarmH(2:nHarmHF).^2)) / I1arm * 100;

% 3.3 功率因数
Vrms = sqrt(mean(vW.^2));
Irms = sqrt(mean(iW.^2));
P    = mean(vW .* iW);
S    = Vrms * Irms;
PF   = P / S;
PF1  = (Vrms * I1sum / sqrt(2)) / S;             % 基波功率因数

fprintf('\n================ 总电流指标 ================\n');
fprintf('Vrms            : %8.2f V\n', Vrms);
fprintf('Irms            : %8.2f A\n', Irms);
fprintf('P / S           : %8.1f W / %8.1f VA\n', P, S);
fprintf('PF (含纹波)     : %8.4f\n', PF);
fprintf('PF (基波)       : %8.4f\n', PF1);
fprintf('THD (2~%d 次)   : %8.2f %%\n', nHarmLF, thdSumLF);
fprintf('THD (2~%d 次)  : %8.2f %%\n', nHarmHF, thdSumHF);
fprintf('单桥臂 THD (2~%d): %6.2f %%\n', nHarmHF, thdArmHF);
fprintf('母线电压        : %8.1f V (纹波 %5.1f V p-p)\n', mean(vCW), max(vCW) - min(vCW));
fprintf('============================================\n\n');

%% ---------------- 4. 绘图（2x3，白底） ----------------
fig = figure('Color', 'w', 'Units', 'centimeters', 'Position', [2 2 26 15.5]);
tl = tiledlayout(fig, 2, 3, 'Padding', 'compact', 'TileSpacing', 'compact');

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

% (c) 四个桥臂电流（工频峰值处放大 400 us，看清交错） --------------------
ax = nexttile(tl);
CM = [c1; c2; c3; c4];
[~, iVpk] = max(vW);
i0 = max(1, iVpk - round(200e-6/dt));
i1 = min(N, iVpk + round(200e-6/dt));
tz = tw(i0:i1);
hold(ax, 'on');
hLine = gobjects(1, 4);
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
    'Location', 'southoutside', 'Orientation', 'horizontal', 'Box', 'off', 'FontSize', 7);
xlim([tz(1) tz(end)]);

% (d) 母线电容电压 -------------------------------------------------------
ax = nexttile(tl);
plot(tw, vCW, 'Color', c4, 'LineWidth', 0.9);
styleAx(ax);
xlabel('Time (ms)');
ylabel('v_{C} (V)');
title('(d) Bus capacitor voltage', 'FontWeight', 'bold');
xlim([tw(1) tw(end)]);
text(0.03, 0.06, sprintf('mean %.1f V, ripple %.1f V_{pp}', mean(vCW), max(vCW) - min(vCW)), ...
    'Units', 'normalized', 'FontSize', 8, 'Color', cG);

% (e) i_ac 谐波 / THD ----------------------------------------------------
ax = nexttile(tl);
hSel = 2:nHarmLF;
bar(ax, hSel, IsumH(hSel) / I1sum * 100, 0.75, 'FaceColor', c1, ...
    'EdgeColor', 'k', 'LineWidth', 0.3);
styleAx(ax);
xlabel('Harmonic order');
ylabel('Amplitude (% of fund.)');
title('(e) i_{ac} spectrum', 'FontWeight', 'bold');
xlim([1.5 nHarmLF + 0.5]);
yl = [0 max(0.05, 1.25 * max(IsumH(hSel) / I1sum * 100))];
ylim(yl);
text(0.96, 0.94, sprintf('THD_{2-40} = %.2f %%\nTHD_{2-200} = %.2f %%', thdSumLF, thdSumHF), ...
    'Units', 'normalized', 'HorizontalAlignment', 'right', 'VerticalAlignment', 'top', 'FontSize', 8);

% (f) 第一桥臂电流谐波 / THD ---------------------------------------------
ax = nexttile(tl);
bar(ax, hSel, IarmH(hSel) / I1arm * 100, 0.75, 'FaceColor', c2, ...
    'EdgeColor', 'k', 'LineWidth', 0.3);
styleAx(ax);
xlabel('Harmonic order');
ylabel('Amplitude (% of fund.)');
title('(f) i_{La1} spectrum', 'FontWeight', 'bold');
xlim([1.5 nHarmLF + 0.5]);
ylim([0 max(0.05, 1.25 * max(IarmH(hSel) / I1arm * 100))]);
text(0.96, 0.94, sprintf('THD_{2-40} = %.2f %%\nTHD_{2-200} = %.2f %%', thdArmLF, thdArmHF), ...
    'Units', 'normalized', 'HorizontalAlignment', 'right', 'VerticalAlignment', 'top', 'FontSize', 8);

title(tl, ['4-phase interleaved totem-pole PFC  (window = last ' num2str(nCycle) ...
    ' line cycles, t_{end} = ' num2str(t(end)*1e3, '%.0f') ' ms)'], ...
    'FontName', 'Times New Roman', 'FontSize', 10);

%% ---------------- 局部函数 ----------------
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
