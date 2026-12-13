"""i_ac 频谱与开关频率分布图（回答：交错后开关谐波落在什么频段）"""
import numpy as np
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt

plt.rcParams.update({"font.family": "serif",
                     "font.serif": ["Times New Roman", "DejaVu Serif"],
                     "mathtext.fontset": "stix", "font.size": 8,
                     "axes.linewidth": 0.8, "xtick.direction": "in",
                     "ytick.direction": "in", "xtick.top": True, "ytick.right": True})

P = r"D:\wangz\WorkSpace\pfc_tcm\06_Sim_model\pfc_tcm_ac.csv"
d = np.loadtxt(P, delimiter=",", skiprows=1)
t = d[:, 0]; vac = d[:, 1]; iac = d[:, 2]; iph = d[:, 3:7]; vc = d[:, 7]
fs = 1 / (t[1] - t[0]); TON = 4.13e-6

i0 = np.searchsorted(t, 0.3)
x = iac[i0:]
N = len(x)
X = np.fft.rfft(x)
k = np.arange(len(X))
f = k * fs / N
A = np.abs(X) * 2 / N
A[0] /= 2
k1 = np.argmin(abs(f - 50))
A1 = A[k1]
pct = 100 * A / A1
rms1 = A1 / np.sqrt(2)


def band(a, b):
    m = (f >= a) & (f < b)
    m[k1] = False
    return 100 * np.sqrt((A[m] ** 2).sum() / 2) / rms1


thd50 = band(1, 2500)
thd2000 = band(1, 100000)
thd_all = band(1, 1e6)

fig, ax = plt.subplots(1, 2, figsize=(7.2, 2.85), dpi=300, constrained_layout=True)

# ---------------- (a) 频谱 ----------------
m = (f >= 500) & (f <= 1e6)
ax[0].semilogy(f[m] / 1e3, pct[m], lw=0.25, color="#1f3f6b")
ax[0].set_xscale("log")
ax[0].set_xlim(0.5, 1000)
ax[0].set_ylim(2e-4, 400)
ax[0].axvline(2.5, color="k", ls="--", lw=0.6)
ax[0].axvline(100, color="k", ls="--", lw=0.6)
ax[0].axvspan(200, 1000, color="#d95f02", alpha=0.10)
ax[0].text(2.2, 250, "50th\n2.5 kHz", ha="right", va="top", fontsize=6.5)
ax[0].text(90, 250, "2000th\n100 kHz", ha="right", va="top", fontsize=6.5)
ax[0].text(930, 2.2e-1, "4$f_{sw}$ band\n200 kHz–1 MHz",
           ha="right", va="bottom", fontsize=6.0, color="#a04000")
ax[0].set_xlabel("Frequency (kHz)")
ax[0].set_ylabel("Amplitude (% of fundamental)")
ax[0].set_title("(a) i$_{ac}$ spectrum", fontweight="bold", fontsize=8.5)
ax[0].grid(True, which="major", lw=0.3, alpha=0.3)
ax[0].grid(True, which="minor", lw=0.15, alpha=0.12)
ax[0].text(0.015, 0.04,
           "THD$_{0-50}$ = %.2f %%   THD$_{0-2000}$ = %.2f %%   THD$_{0-1M}$ = %.2f %%"
           % (thd50, thd2000, thd_all),
           transform=ax[0].transAxes, fontsize=6.5,
           bbox=dict(fc="w", ec="0.6", lw=0.3, pad=2))

# ---------------- (b) 开关频率 ----------------
tw = np.linspace(0.400, 0.420, 6001)
vw = np.interp(tw, t, vac)
Vw = np.interp(tw, t, vc)
fsw = (Vw - np.abs(vw)) / (TON * Vw) / 1e3

ax[1].plot((tw - 0.4) * 1e3, fsw, color="#1f77b4", lw=1.1)
ax[1].plot((tw - 0.4) * 1e3, 4 * fsw, color="#d62728", lw=1.1)

xph = iph[:, 0]
pk = np.where((xph[1:-1] > xph[:-2]) & (xph[1:-1] >= xph[2:]))[0] + 1
bins = np.arange(0.400, 0.4205, 0.0005)
cnt, _ = np.histogram(t[pk], bins)
ax[1].plot((bins[:-1] - 0.4) * 1e3 + 0.25, cnt / 0.0005 / 1e3, "o", ms=2.0,
           mfc="w", mec="#1f77b4", mew=0.5)

ax[1].axhline(100, color="k", ls="--", lw=0.6)
ax[1].text(19.7, 112, "2000th = 100 kHz", ha="right", fontsize=6.5)
ax[1].text(5.0, 245, "4$f_{sw}$ (interleaved)", color="#d62728", fontsize=6.5, ha="center")
ax[1].text(1.6, 345, "instantaneous $f_{sw}$", color="#1f77b4", fontsize=6.5, ha="left")
ax[1].text(9.0, 40, "measured", color="#1f77b4", fontsize=6.5, ha="center")

ax[1].set_xlabel("Time within one line cycle (ms)")
ax[1].set_ylabel("Frequency (kHz)")
ax[1].set_title("(b) switching frequency vs. time", fontweight="bold", fontsize=8.5)
ax[1].set_xlim(0, 20)
ax[1].set_ylim(0, 1050)
ax[1].grid(True, lw=0.3, alpha=0.25)

fig.savefig("switching_spectrum.png", dpi=300)
print("THD0-50 %.2f  THD0-2000 %.2f  THD0-1M %.2f" % (thd50, thd2000, thd_all))
print("saved switching_spectrum.png")
