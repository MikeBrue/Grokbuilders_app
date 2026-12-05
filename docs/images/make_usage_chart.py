#!/usr/bin/env python3
import matplotlib.pyplot as plt
import matplotlib.ticker as mticker
import numpy as np
from pathlib import Path

days = [
    "Mon\nNov 23",
    "Tue\nNov 24",
    "Wed\nNov 25",
    "Thu\nNov 26",
    "Fri\nNov 27",
    "Sat\nNov 28",
    "Sun\nNov 29",
    "Mon\nNov 30",
]

series = [
    ("Grok Bot",    [5, 16, 2, 13, 5, 4, 3, 7],  "#0072B2"),
    ("Eng_sysEng",  [0,  0, 0,  0, 0, 0, 0, 12], "#009E73"),
    ("Engineering", [2,  0, 0,  0, 0, 0, 1, 7],  "#D55E00"),
    ("News",        [1,  2, 1,  1, 1, 1, 1, 2],  "#CC79A7"),
    ("Finance",     [0,  0, 0,  0, 0, 6, 0, 1],  "#E69F00"),
    ("Other",       [4,  1, 1,  0, 0, 0, 0, 0],  "#999999"),
]

x = np.arange(len(days))
width = 0.72
totals = np.zeros(len(days))
for _, vals, _ in series:
    totals += np.array(vals, dtype=float)

fig, ax = plt.subplots(figsize=(12.5, 7.6), dpi=160)
fig.patch.set_facecolor("#FFFFFF")
ax.set_facecolor("#FAFBFC")

bottoms = np.zeros(len(days))
bars_by_series = []
for name, vals, color in series:
    vals_arr = np.array(vals, dtype=float)
    bars = ax.bar(
        x, vals_arr, width, bottom=bottoms, label=name, color=color,
        edgecolor="white", linewidth=0.6, zorder=3,
    )
    bars_by_series.append((bars, vals_arr, bottoms.copy()))
    bottoms += vals_arr

for bars, vals_arr, base in bars_by_series:
    for rect, v, b in zip(bars, vals_arr, base):
        if v >= 2:
            ax.text(
                rect.get_x() + rect.get_width() / 2,
                b + v / 2,
                f"{int(v)}%",
                ha="center", va="center",
                fontsize=8.5, color="white", fontweight="bold",
                zorder=4,
            )

for i, t in enumerate(totals):
    ax.text(
        x[i], t + 0.7, f"{int(t)}%",
        ha="center", va="bottom",
        fontsize=9.5, fontweight="bold", color="#1F2933",
    )

ax.set_xticks(x)
ax.set_xticklabels(days, fontsize=10, color="#1F2933")
ax.set_ylabel("Share of all Grok Bot usage this week (%)", fontsize=11, color="#1F2933")
ax.set_ylim(0, 36)
ax.yaxis.set_major_locator(mticker.MultipleLocator(5))
ax.yaxis.set_major_formatter(mticker.FormatStrFormatter("%d%%"))
ax.tick_params(axis="y", labelsize=9.5, colors="#3E4C59")
ax.tick_params(axis="x", length=0)
ax.spines["top"].set_visible(False)
ax.spines["right"].set_visible(False)
ax.spines["left"].set_color("#CBD2D9")
ax.spines["bottom"].set_color("#CBD2D9")
ax.yaxis.grid(True, linestyle="--", linewidth=0.6, color="#E4E7EB", zorder=0)
ax.set_axisbelow(True)

leg = ax.legend(
    loc="upper left", frameon=True, framealpha=0.95,
    facecolor="white", edgecolor="#E4E7EB",
    fontsize=9, title="Bot", title_fontsize=9,
    borderpad=0.7,
)
leg.get_title().set_fontweight("bold")

fig.subplots_adjust(left=0.07, right=0.98, top=0.84, bottom=0.16)

fig.text(
    0.07, 0.955,
    "Grok Bot usage by day and bot",
    fontsize=16, fontweight="bold", color="#1F2933", ha="left", va="bottom",
)
fig.text(
    0.07, 0.915,
    "Nov 23-30, 2026 (UTC)  ·  Weekly usage limit: 48.9% used (shared with other apps); of that, Grok Bot used 46%",
    fontsize=9, color="#52606D", ha="left", va="bottom",
)
fig.text(
    0.07, 0.03,
    "Each bar is that day's share of all Grok Bot usage this week, split by bot. Token counts aren't available.",
    fontsize=7.5, color="#616E7C", ha="left", va="bottom",
)
fig.text(
    0.07, 0.01,
    "Other includes Eng_fmea, ENG_comp, Eng_team, Eng_mech, and deleted bots, group chats, and other people's bots. Values under 1% are grouped into Other.",
    fontsize=7.5, color="#616E7C", ha="left", va="bottom",
)

out = Path("/workspace/weekly-usage-by-bot-chart/usage-nov-23-30-2026.png")
fig.savefig(out, dpi=160, facecolor=fig.get_facecolor())
print(out)
print(out.stat().st_size)
