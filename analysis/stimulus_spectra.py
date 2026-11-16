#!/usr/bin/env python3
"""Spectral and interaural differences between each condition and the hidden reference (listening test v4).

    python -I analysis/stimulus_spectra.py --stimuli <site repository>/configs/listening_test_v4 \
        [--out results/stimuli] [--scores results/screening/scores_long.csv]

Reads the 12 test pages of configs/listening_test_v4/manifest.json (training pages are left out) and
compares every condition with the hidden reference of its page, in each ear. The audio files are not part
of this repository: --stimuli is the folder their manifest paths (audio/<name>.wav) are relative to, i.e.
configs/listening_test_v4 of the repository of the test site. The files are the ones the listeners heard:
time- and polarity-aligned to the reference, high-passed at 80 Hz and each normalised to -23 LUFS. Level differences are therefore differences in spectral balance at equal loudness:
a render that lacks treble comes out slightly louder below 1 kHz.

Measures (per clip, condition, ear and 1/3-octave band, nominal 50 Hz ... 20 kHz, IEC 61260 base-10 edges)
  band level   Welch PSD (Hann, 32768 samples = 0.68 s, 50 % overlap; 1.46 Hz bins, so even the 50 Hz
               band has 8 bins) summed over the band's bins. dlevel = condition - reference, in dB.
               A 3rd-order Butterworth 1/3-octave filter bank (zero phase) gives nearly the same
               differences; the script prints how close (single bands differ most where a strong
               partial sits near a band edge, the range means hardly at all).
  ILD          left - right band level; dild = ILD(condition) - ILD(reference).
  IACC         max |normalised interaural cross-correlation| within +-1 ms, in 50-ms frames (25-ms hop),
               averaged over the frames within 40 dB of the loudest frame (fades and pauses left out).
               Broadband, and per band on the filter-bank outputs. diacc = condition - reference.
  Bands where a condition is more than 30 dB below the reference (the LP 3.5 kHz anchor above its cut-off)
  get no interaural values: the listener cannot hear interaural cues there.

Summaries (per clip and condition, then mean/SD/min/max over the clips of a dataset)
  dlevel_lt1k / dlevel_1k3k / dlevel_gt3k: mean dlevel over the bands with centre frequency < 1 kHz,
  1-3 kHz and >= 3 kHz (13, 5 and 9 bands), each band weighted equally, both ears averaged (also per ear).
  spec_rms: RMS of dlevel over all bands and both ears (the spectral distance; per ear too).
  spec_rms_lt1k / _1k3k / _gt3k: the same RMS within each range (where the distance comes from).
  dild_mae: mean |dild| over the bands. iacc, diacc: broadband; diacc_band_*: mean band diacc per range.
  ref_gt3k_share_db: the reference's power at >= 3 kHz re its total power (how bright the clip is).

Ratings (exploratory, the only use of participant data): mean rating per clip x condition of the kept
listeners (results/screening/scores_long.csv, the final kept set from analyze_with_added_rule.py: test_id foa2bin_v4,
criterion overall, no repeated pages), Spearman correlation with spec_rms and dlevel_gt3k: across conditions per dataset and
pooled, with and without the LP anchor (n = clips x conditions, t approximation), and within each condition
across the clips of a dataset (n = clips, exact permutation p). Few points and many tests: descriptive
only, no correction for multiplicity.

Output (--out, default results/stimuli; the rating means come from the public data)
  stimulus_bands_vs_reference.csv     one row per clip x condition x band (reference rows: absolute levels)
  stimulus_summary_per_clip.csv       one row per clip x condition
  stimulus_summary_per_dataset.csv    long: dataset x condition x measure, mean/SD/min/max over clips
  stimulus_vs_ratings_per_clip.csv    clip x condition: mean rating next to the stimulus measures
  stimulus_vs_ratings_spearman.csv    the correlations
  stimulus_level_difference.pdf/.png  dlevel vs frequency per dataset (drawn by R/ggplot2 through Rscript,
                                      so no matplotlib is needed; --no-figure skips it)
"""
from __future__ import annotations

import argparse
import itertools
import json
import shutil
import subprocess
import sys
from pathlib import Path

import numpy as np
import pandas as pd
import soundfile as sf
from scipy import signal, stats

REPO = Path(__file__).resolve().parents[1]
CONFIG = REPO / "configs/listening_test_v4"
TEST_ID = "foa2bin_v4"

CONDITIONS = ["proposed_crm_v2", "zhu2022", "a2b_btpab", "anchor_foa_cardioid", "anchor_lp3500"]
DATASETS = ["zhu", "marco"]
EARS = ["left", "right"]

# IEC 61260 base-10 1/3-octave bands: exact centres 1000 * 10^(k/10), nominal labels for printing
BAND_K = np.arange(-13, 14)                      # 50 Hz ... 20 kHz
FC = 1000.0 * 10.0 ** (BAND_K / 10.0)
F_LO, F_HI = FC * 10 ** (-1 / 20), FC * 10 ** (1 / 20)
NOMINAL = [50, 63, 80, 100, 125, 160, 200, 250, 315, 400, 500, 630, 800, 1000, 1250, 1600, 2000, 2500,
           3150, 4000, 5000, 6300, 8000, 10000, 12500, 16000, 20000]
RANGES = {"lt1k": BAND_K < 0,                      # 50 ... 800 Hz
          "1k3k": (BAND_K >= 0) & (BAND_K < 5),      # 1 ... 2.5 kHz
          "gt3k": BAND_K >= 5}                       # 3.15 ... 20 kHz

NPERSEG = 32768
FRAME_S, HOP_S, MAX_LAG_S, FRAME_FLOOR_DB = 0.050, 0.025, 0.001, -40.0
INAUDIBLE_DB = -30.0
PREDICTORS = ["spec_rms_db", "dlevel_gt3k_db"]   # of the mean rating (exploratory)
EXACT_MAX_N = 8                                 # exact Spearman p up to this n (8! permutations)


# ----------------------------------------------------------------------------- signal measures

def band_levels_welch(x: np.ndarray, fs: int) -> np.ndarray:
    """Band levels in dB (re full scale) per channel: shape (2, n_bands)."""
    f, pxx = signal.welch(x, fs=fs, window="hann", nperseg=NPERSEG, noverlap=NPERSEG // 2,
                          detrend=False, scaling="density", axis=0)
    df = f[1] - f[0]
    p = np.array([[pxx[(f >= lo) & (f < hi), ch].sum() * df for lo, hi in zip(F_LO, F_HI)]
                  for ch in range(x.shape[1])])
    return 10 * np.log10(np.maximum(p, 1e-30))


def filter_bank(fs: int):
    return [signal.butter(3, [lo, hi], btype="bandpass", fs=fs, output="sos") for lo, hi in zip(F_LO, F_HI)]


def iacc(left: np.ndarray, right: np.ndarray, fs: int) -> float:
    """Frame-averaged IACC (max |normalised cross-correlation| within +-MAX_LAG_S)."""
    n, hop, lag = round(FRAME_S * fs), round(HOP_S * fs), round(MAX_LAG_S * fs)
    fl = np.lib.stride_tricks.sliding_window_view(left, n)[::hop]
    fr = np.lib.stride_tricks.sliding_window_view(right, n)[::hop]
    nfft = 1 << int(np.ceil(np.log2(n + lag)))
    c = np.fft.irfft(np.conj(np.fft.rfft(fl, nfft, axis=1)) * np.fft.rfft(fr, nfft, axis=1), nfft, axis=1)
    c = np.concatenate([c[:, -lag:], c[:, :lag + 1]], axis=1)          # lags -lag ... +lag
    el, er = (fl ** 2).sum(axis=1), (fr ** 2).sum(axis=1)
    rho = np.abs(c).max(axis=1) / np.sqrt(np.maximum(el * er, 1e-300))
    e = el + er
    keep = e >= e.max() * 10 ** (FRAME_FLOOR_DB / 10)
    return float(rho[keep].mean())


def measure_file(x: np.ndarray, fs: int, bank) -> dict:
    out = {"level": band_levels_welch(x, fs), "iacc": iacc(x[:, 0], x[:, 1], fs)}
    lev_fb, iacc_b = [], []
    for sos in bank:
        y = signal.sosfiltfilt(sos, x, axis=0)
        lev_fb.append(10 * np.log10(np.maximum((y ** 2).mean(axis=0), 1e-30)))
        iacc_b.append(iacc(y[:, 0], y[:, 1], fs))
    out["level_fb"] = np.array(lev_fb).T                                  # (2, n_bands)
    out["iacc_band"] = np.array(iacc_b)
    return out


# ----------------------------------------------------------------------------- tables

def analyse_stimuli(stimuli: Path) -> tuple[pd.DataFrame, pd.DataFrame]:
    manifest = json.loads((CONFIG / "manifest.json").read_text())
    pages = [p for p in manifest if p["role"] == "test"]
    if not pages:
        sys.exit("no test pages in the manifest")
    missing = [p["stimuli"][c]["file"] for p in pages for c in ["reference", *CONDITIONS]
               if not (stimuli / p["stimuli"][c]["file"]).exists()]
    if missing:
        sys.exit(f"{len(missing)} stimulus file(s) not found under {stimuli} (e.g. {missing[0]}); the audio is not "
                 f"in this repository: give --stimuli <site repository>/configs/listening_test_v4")
    fs_seen, bank, rows, clip_rows = None, None, [], []
    for page in pages:
        meas, n_frames = {}, set()
        for cond in ["reference", *CONDITIONS]:
            x, fs = sf.read(stimuli / page["stimuli"][cond]["file"], dtype="float64", always_2d=True)
            if x.shape[1] != 2:
                sys.exit(f"{page['page_id']} {cond}: {x.shape[1]} channels, expected 2")
            if fs_seen is None:
                fs_seen, bank = fs, filter_bank(fs)
            elif fs != fs_seen:
                sys.exit(f"{page['page_id']} {cond}: {fs} Hz, expected {fs_seen}")
            n_frames.add(len(x))
            meas[cond] = measure_file(x, fs, bank)
        if len(n_frames) != 1:
            print(f"warning: {page['page_id']}: files differ in length {sorted(n_frames)}", file=sys.stderr)
        ref = meas["reference"]
        ild_ref = ref["level"][0] - ref["level"][1]
        for cond in ["reference", *CONDITIONS]:
            m = meas[cond]
            d = m["level"] - ref["level"]                                   # (2, n_bands)
            d_fb = m["level_fb"] - ref["level_fb"]
            dmean = d.mean(axis=0)
            audible = dmean >= INAUDIBLE_DB
            dild = np.where(audible, (m["level"][0] - m["level"][1]) - ild_ref, np.nan)
            diacc = np.where(audible, m["iacc_band"] - ref["iacc_band"], np.nan)
            for b in range(len(FC)):
                rows.append(dict(dataset=page["dataset"], clip=page["clip"], condition=cond,
                                 band_hz=NOMINAL[b], fc_hz=round(FC[b], 1),
                                 range=next(k for k, v in RANGES.items() if v[b]),
                                 level_left_db=m["level"][0, b], level_right_db=m["level"][1, b],
                                 dlevel_left_db=d[0, b], dlevel_right_db=d[1, b], dlevel_db=dmean[b],
                                 dlevel_fb_db=d_fb[:, b].mean(),
                                 ild_db=m["level"][0, b] - m["level"][1, b], dild_db=dild[b],
                                 iacc=m["iacc_band"][b], diacc=diacc[b]))
            if cond == "reference":
                continue
            r = dict(dataset=page["dataset"], clip=page["clip"], clip_name=page["clip_name"], condition=cond)
            for k, sel in RANGES.items():
                r[f"dlevel_{k}_db"] = dmean[sel].mean()
            r["spec_rms_db"] = np.sqrt((d ** 2).mean())
            for k, sel in RANGES.items():                   # where the spectral distance comes from
                r[f"spec_rms_{k}_db"] = np.sqrt((d[:, sel] ** 2).mean())
            for e, ear in enumerate(EARS):
                for k, sel in RANGES.items():
                    r[f"dlevel_{k}_{ear}_db"] = d[e, sel].mean()
                r[f"spec_rms_{ear}_db"] = np.sqrt((d[e] ** 2).mean())
            r["dild_mae_db"] = np.nanmean(np.abs(dild))
            for k, sel in RANGES.items():
                r[f"dild_mae_{k}_db"] = np.nanmean(np.abs(dild[sel])) if audible[sel].any() else np.nan
            r["iacc_ref"], r["iacc"] = ref["iacc"], m["iacc"]
            r["diacc"] = m["iacc"] - ref["iacc"]
            for k, sel in RANGES.items():
                r[f"diacc_band_{k}"] = np.nanmean(diacc[sel]) if audible[sel].any() else np.nan
            r["n_bands_inaudible"] = int((~audible).sum())
            # how much treble the clip has at all: a treble deficit matters less on a dark clip
            p_ref = 10 ** (ref["level"] / 10)
            share = p_ref[:, RANGES["gt3k"]].sum(axis=1) / p_ref.sum(axis=1)
            r["ref_gt3k_share_db"] = float(np.mean(10 * np.log10(share)))
            clip_rows.append(r)
    bands = pd.DataFrame(rows)
    ref_rows = bands["condition"] == "reference"
    # the reference rows keep their absolute levels and IACC; their differences are zero by definition
    bands.loc[ref_rows, ["dlevel_left_db", "dlevel_right_db", "dlevel_db", "dlevel_fb_db", "dild_db", "diacc"]] = np.nan
    return bands, pd.DataFrame(clip_rows)


def dataset_summary(clip: pd.DataFrame) -> pd.DataFrame:
    measures = [c for c in clip.columns if c not in ("dataset", "clip", "clip_name", "condition")]
    long = clip.melt(id_vars=["dataset", "clip", "condition"], value_vars=measures, var_name="measure")
    g = long.groupby(["dataset", "condition", "measure"], sort=False)["value"]
    out = g.agg(n_clips="count", mean="mean", sd="std", min="min", max="max").reset_index()
    out["measure"] = pd.Categorical(out["measure"], measures)
    return out.sort_values(["dataset", "condition", "measure"], key=_order).reset_index(drop=True)


def _order(s: pd.Series):
    if s.name == "dataset":
        return s.map({d: i for i, d in enumerate(DATASETS)})
    if s.name == "condition":
        return s.map({c: i for i, c in enumerate(CONDITIONS)})
    return s


def rating_means(scores_csv: Path, test_id: str) -> pd.DataFrame:
    s = pd.read_csv(scores_csv)
    rep = s["repeat"].astype(str).str.lower() == "true"
    kept = s["kept"].astype(str).str.lower() == "true"
    s = s[(s["test_id"] == test_id) & (s["criterion"] == "overall") & kept & ~rep]
    if s.empty:
        sys.exit(f"{scores_csv}: no kept non-repeat ratings of {test_id}")
    per_page = s.groupby(["participant_id", "clip"]).size()
    n_cond = len(CONDITIONS) + 1                                # with the hidden reference
    if (per_page != n_cond).any():
        sys.exit(f"{scores_csv}: some listener has other than {n_cond} ratings on one clip")
    return (s.groupby(["dataset", "clip", "stimulus"])["score"]
            .agg(rating_mean="mean", rating_median="median", n_listeners="count").reset_index()
            .rename(columns={"stimulus": "condition"}))


def spearman(x, y) -> tuple[float, float, str]:
    """Spearman rho and two-sided p; exact (all permutations) for small n, where the t approximation is poor."""
    rx, ry = stats.rankdata(x), stats.rankdata(y)
    rho = float(np.corrcoef(rx, ry)[0, 1])
    if len(rx) > EXACT_MAX_N:
        return rho, float(stats.spearmanr(x, y)[1]), "t approximation"
    perm = np.array([np.corrcoef(rx, ry[list(q)])[0, 1] for q in itertools.permutations(range(len(ry)))])
    return rho, float(np.mean(np.abs(perm) >= abs(rho) - 1e-12)), "exact permutation"


def spearman_table(merged: pd.DataFrame) -> pd.DataFrame:
    """Across conditions (per dataset and pooled), then within each condition across the clips of a dataset."""
    no_lp = [c for c in CONDITIONS if c != "anchor_lp3500"]
    groups = [("across conditions", name, conds, ds)
              for name, conds in [("all 5", CONDITIONS), ("without LP anchor", no_lp)]
              for ds in [*DATASETS, "pooled"]]
    groups += [("within condition", c, [c], ds) for c in CONDITIONS for ds in DATASETS]
    rows = []
    for x in PREDICTORS:
        for scope, name, conds, ds in groups:
            d = merged[merged["condition"].isin(conds) & ((merged["dataset"] == ds) | (ds == "pooled"))]
            rho, p, how = spearman(d[x].to_numpy(), d["rating_mean"].to_numpy())
            rows.append(dict(predictor=x, scope=scope, conditions=name, dataset=ds, n=len(d),
                             n_clips=d["clip"].nunique(), n_conditions=d["condition"].nunique(),
                             rho=rho, p_uncorrected=p, p_method=how))
    return pd.DataFrame(rows)


# ----------------------------------------------------------------------------- figure (R, ggplot2)

R_FIGURE = r"""
suppressPackageStartupMessages({library(ggplot2); library(dplyr); library(readr)})
args <- commandArgs(trailingOnly = TRUE)
out_dir <- args[1]
cond_levels <- c("proposed_crm_v2", "zhu2022", "a2b_btpab", "anchor_foa_cardioid", "anchor_lp3500")
cond_labels <- c("CRM-v2", "Zhu U-Net", "A2B", "Cardioid decode", "Anchor: LP 3.5 kHz")
cols <- setNames(c("#0072B2", "#E69F00", "#009E73", "grey35", "grey65"), cond_labels)    # Okabe-Ito + greys
ltys <- setNames(c("solid", "solid", "solid", "22", "solid"), cond_labels)
ds_lab <- c(zhu = "Zhu et al. (H3-VR + KU100)", marco = "3D-MARCo (Ambeo + KU100)")
b <- read_csv(file.path(out_dir, "stimulus_bands_vs_reference.csv"), show_col_types = FALSE) %>%
  filter(condition %in% cond_levels) %>%
  mutate(condition = factor(cond_labels[match(condition, cond_levels)], levels = cond_labels),
         dataset = factor(ds_lab[dataset], levels = ds_lab))
# strip label with the number of clips, so it stays right if the stimuli change
n_clips <- b %>% distinct(dataset, clip) %>% count(dataset)
strip <- setNames(sprintf("%s, %d clips", as.character(n_clips$dataset), n_clips$n), as.character(n_clips$dataset))
b <- b %>% mutate(dataset = factor(strip[as.character(dataset)], levels = strip[ds_lab]))
m <- b %>% group_by(dataset, condition, band_hz) %>% summarise(dlevel_db = mean(dlevel_db), .groups = "drop")
ylim <- c(-15, 18)   # the LP anchor leaves the panel above 3.5 kHz on purpose
p <- ggplot(b, aes(band_hz, dlevel_db, colour = condition, linetype = condition)) +
  annotate("rect", xmin = 0, xmax = Inf, ymin = -2, ymax = 2, fill = "grey88", alpha = 0.6) +
  geom_hline(yintercept = 0, linewidth = 0.3, colour = "grey45") +
  geom_vline(xintercept = c(1000, 3000), linewidth = 0.25, colour = "grey60", linetype = "dotted") +
  geom_line(aes(group = interaction(clip, condition)), linewidth = 0.25, alpha = 0.35) +
  geom_line(data = m, linewidth = 0.8) +
  facet_wrap(~dataset, nrow = 1) +
  scale_x_log10(breaks = c(63, 125, 250, 500, 1000, 2000, 4000, 8000, 16000),
                labels = c("63", "125", "250", "500", "1k", "2k", "4k", "8k", "16k"), expand = c(0.01, 0)) +
  scale_y_continuous(breaks = seq(-15, 15, 5)) +
  scale_colour_manual(values = cols, name = NULL) +
  scale_linetype_manual(values = ltys, name = NULL) +
  coord_cartesian(ylim = ylim) +
  labs(x = "1/3-octave band centre frequency (Hz)", y = "Level re hidden reference (dB)") +
  theme_bw(base_size = 8) +
  theme(legend.position = "bottom", legend.key.width = unit(1.6, "lines"), panel.grid.minor = element_blank(),
        panel.grid.major = element_line(colour = "grey94", linewidth = 0.25),
        strip.background = element_rect(fill = "grey95"), legend.margin = margin(0, 0, 0, 0))
f <- file.path(out_dir, "stimulus_level_difference")
ggsave(paste0(f, ".pdf"), p, width = 7, height = 3.3, device = cairo_pdf)
ggsave(paste0(f, ".png"), p, width = 7, height = 3.3, dpi = 300)
"""


def draw_figure(out: Path, rscript: str | None) -> None:
    exe = rscript or shutil.which("Rscript")
    if not exe:
        print("warning: Rscript not found; figure skipped (give --rscript)", file=sys.stderr)
        return
    res = subprocess.run([exe, "--vanilla", "-e", R_FIGURE, str(out)], capture_output=True, text=True)
    if res.returncode != 0:
        print(f"warning: the figure failed:\n{res.stderr}", file=sys.stderr)


# ----------------------------------------------------------------------------- main

def print_checks(bands: pd.DataFrame, clip: pd.DataFrame) -> None:
    pd.set_option("display.width", 200)
    aud = bands[(bands["condition"] != "reference") & (bands["dlevel_db"] >= INAUDIBLE_DB)].copy()
    dev = (aud["dlevel_db"] - aud["dlevel_fb_db"]).abs()
    rng = aud.groupby(["clip", "condition", "range"])[["dlevel_db", "dlevel_fb_db"]].mean()
    print(f"Welch vs filter bank, |difference of dlevel| over the audible bands: median {dev.median():.2f}, "
          f"95th percentile {dev.quantile(0.95):.2f}, max {dev.max():.2f} dB; "
          f"of the range means: max {(rng['dlevel_db'] - rng['dlevel_fb_db']).abs().max():.2f} dB")

    cols = ["dlevel_lt1k_db", "dlevel_1k3k_db", "dlevel_gt3k_db", "spec_rms_db", "spec_rms_lt1k_db",
            "spec_rms_1k3k_db", "spec_rms_gt3k_db", "dild_mae_db", "iacc_ref", "iacc", "diacc_band_gt3k"]
    print("\nMean over clips:")
    print(clip.groupby(["dataset", "condition"], sort=False)[cols].mean().round(2).to_string())

    # per Zhu clip: the level differences at >= 3 kHz and at 1-3 kHz, the proposed clips 3-7 dB below the
    # reference at >= 3 kHz, and the range of zhu2022 and A2B there
    z = clip[clip["dataset"] == "zhu"]
    for k in ["gt3k", "1k3k"]:
        print(f"\nZhu clips, mean level difference in the {k} bands (dB):")
        print(z.pivot(index="clip", columns="condition", values=f"dlevel_{k}_db")[CONDITIONS].round(1).to_string())
    prop = z[z["condition"] == "proposed_crm_v2"].set_index("clip")["dlevel_gt3k_db"]
    in_3_7 = prop[(prop <= -3) & (prop >= -7)]
    print(f"\nproposed, >= 3 kHz: {len(in_3_7)} of {len(prop)} Zhu clips lack 3-7 dB ({', '.join(in_3_7.index)}); "
          f"others: {', '.join(f'{c} {v:+.1f}' for c, v in prop.drop(in_3_7.index).items())} dB")
    for c in ["zhu2022", "a2b_btpab"]:
        v = z[z["condition"] == c]["dlevel_gt3k_db"]
        hb = aud[(aud["dataset"] == "zhu") & (aud["condition"] == c) & (aud["range"] == "gt3k")]["dlevel_db"]
        print(f"{c}, >= 3 kHz: clip means {v.min():+.1f} ... {v.max():+.1f} dB; "
              f"single bands {hb.min():+.1f} ... {hb.max():+.1f} dB")
    # spectral distance per frequency range on Zhu, proposed vs the cardioid decode
    for m in ["spec_rms_db", "spec_rms_lt1k_db", "spec_rms_1k3k_db", "spec_rms_gt3k_db"]:
        w = z.pivot(index="clip", columns="condition", values=m)
        closer = w.index[w["anchor_foa_cardioid"] < w["proposed_crm_v2"]]
        print(f"{m}: cardioid {w['anchor_foa_cardioid'].mean():.1f} vs proposed {w['proposed_crm_v2'].mean():.1f} dB "
              f"(mean of {len(w)} Zhu clips); cardioid closer on {len(closer)} ({', '.join(closer) or 'none'})")


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--stimuli", type=Path, default=CONFIG,
                    help="folder the manifest's audio paths are relative to: configs/listening_test_v4 of the "
                         "test site's repository (default: this repository's, which has no audio)")
    ap.add_argument("--out", type=Path, default=REPO / "results/stimuli", help="output folder (default: results/stimuli)")
    ap.add_argument("--scores", type=Path, default=REPO / "results/screening/scores_long.csv",
                    help="scores_long.csv of the final kept set (default: results/screening/scores_long.csv)")
    ap.add_argument("--test-id", default=TEST_ID)
    ap.add_argument("--rscript", help="Rscript executable for the figure (default: from PATH)")
    ap.add_argument("--no-figure", action="store_true")
    a = ap.parse_args(argv)
    a.out = a.out.expanduser()

    a.out.mkdir(parents=True, exist_ok=True)

    bands, clip = analyse_stimuli(a.stimuli.expanduser().resolve())
    clip = clip.sort_values(["dataset", "clip", "condition"], key=_order).reset_index(drop=True)
    bands.to_csv(a.out / "stimulus_bands_vs_reference.csv", index=False, float_format="%.4g")
    clip.to_csv(a.out / "stimulus_summary_per_clip.csv", index=False, float_format="%.4g")
    dataset_summary(clip).to_csv(a.out / "stimulus_summary_per_dataset.csv", index=False, float_format="%.4g")
    print_checks(bands, clip)

    scores = a.scores.expanduser()
    if scores.exists():
        r = rating_means(scores, a.test_id)
        merged = clip.merge(r, on=["dataset", "clip", "condition"], how="left", validate="one_to_one")
        if merged["rating_mean"].isna().any():
            sys.exit(f"{scores}: no ratings for some clip x condition of the manifest")
        keep = ["dataset", "clip", "condition", "rating_mean", "rating_median", "n_listeners",
                "spec_rms_db", "spec_rms_lt1k_db", "spec_rms_1k3k_db", "spec_rms_gt3k_db",
                "dlevel_lt1k_db", "dlevel_1k3k_db", "dlevel_gt3k_db", "dild_mae_db", "diacc", "diacc_band_gt3k",
                "ref_gt3k_share_db"]
        merged[keep].to_csv(a.out / "stimulus_vs_ratings_per_clip.csv", index=False, float_format="%.4g")
        sp = spearman_table(merged)
        sp.to_csv(a.out / "stimulus_vs_ratings_spearman.csv", index=False, float_format="%.4g")
        print(f"\nExploratory Spearman correlations of the mean rating per clip x condition "
              f"({merged['n_listeners'].max()} kept listeners):")
        print(sp.round(3).to_string(index=False))
    else:
        print(f"\n{scores} not found: no rating correlations", file=sys.stderr)

    if not a.no_figure:
        draw_figure(a.out, a.rscript)
    print(f"\nwritten to {a.out}")


if __name__ == "__main__":
    main()
