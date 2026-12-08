# Analysis for "Belief Systems and Climate Change Discourse in the US Congress"
#
# Sourced by beliefs-congress-speeches.qmd (setup chunk). Builds the objects
# used by the manuscript's tables, figures, and inline R. Run from the project
# root: Rscript scripts/analysis.R

# --- Data ------------------------------------------------------------------
# Speech corpora (Congressional Record floor speeches and Extensions of
# Remarks) and DW-NOMINATE scores matched to each speech. See data/*/README.md.
data_dir <- "data"

read_corpus <- function(folder, nominate_file, label) {
  idx <- read.csv(file.path(data_dir, folder, "index.csv"),
                  stringsAsFactors = FALSE)
  nom <- read.csv(file.path(data_dir, "voteview-nominate", nominate_file),
                  stringsAsFactors = FALSE)
  nom <- nom[, c("speech_id", setdiff(names(nom), names(idx)))]
  df <- merge(idx, nom, by = "speech_id", all.x = TRUE)
  df$corpus <- label
  df$path <- file.path(data_dir, folder, df$file)
  df
}

ct  <- read_corpus("cap-and-trade-congressional-record",
                   "captrade_speech_nominate.csv", "Cap-and-trade")
ira <- read_corpus("ira-congressional-record",
                   "ira_speech_nominate.csv", "IRA/OBBB")

# The corpora have different keyword-hit columns; keep the shared ones
shared   <- intersect(names(ct), names(ira))
speeches <- rbind(ct[, shared], ira[, shared])

# --- Periods ---------------------------------------------------------------
# era: every speech, grouped by the Congresses around each debate.
#   Cap-and-trade = 106th-112th (2000-2012); IRA = 115th-118th (2018-2024,
#   incl. the Green New Deal and Build Back Better); OBBB = 119th (2025-).
# window: debate windows, from the start of each bill's legislative vehicle
#   to its final disposition (NA outside the windows).
#   Cap-and-trade: Waxman-Markey discussion draft released -> Senate
#     leadership drops the climate bill.
#   IRA: Senate adopts the FY2022 budget resolution (S.Con.Res. 14) -> signed.
#   OBBB: House adopts the FY2025 budget resolution (H.Con.Res. 14) -> signed.
# window_congress: the Congress in which each debate took place (robustness
#   check on the window dates).
# climate_rule: kept by the climate-term screen rules (A: dense, B: titled),
#   which are identical in both corpora. FALSE = kept only by rule C
#   (bill_energy): names the period's climate bill and is energy-dense, with
#   the same energy vocabulary in both corpora.
windows <- data.frame(
  window   = c("Cap-and-trade", "IRA", "OBBB"),
  start    = as.Date(c("2009-03-31", "2021-08-11", "2025-02-25")),
  end      = as.Date(c("2010-07-22", "2022-08-16", "2025-07-04")),
  congress = c(111, 117, 119)
)

speeches$date <- as.Date(speeches$date)
speeches$era <- factor(
  cut(speeches$congress, breaks = c(0, 112, 118, Inf),
      labels = windows$window),
  levels = windows$window)
speeches$window <- factor(NA, levels = windows$window)
for (i in seq_len(nrow(windows))) {
  in_w <- speeches$date >= windows$start[i] & speeches$date <= windows$end[i]
  speeches$window[in_w] <- windows$window[i]
}
speeches$in_window <- !is.na(speeches$window)
speeches$window_congress <- factor(
  windows$window[match(speeches$congress, windows$congress)],
  levels = windows$window)
speeches$climate_rule <- speeches$keep_rule %in% c("dense", "titled")

# --- Descriptives ----------------------------------------------------------
n_speeches <- nrow(speeches)
n_members  <- length(unique(speeches$bioGuideId[speeches$bioGuideId != ""]))
n_ct  <- nrow(ct)
n_ira <- nrow(ira)

# --- Coded speeches (codebook v0.5) -----------------------------------------
# LLM codes for the speeches in the three debate windows, built by
# scripts/coding_assemble.R from the raw coder output in output/coding/json/.
# set = "window" is the analysis sample; set = "validation" holds the
# human-coding speeches that fall outside the windows.
coding_dir <- file.path("output", "coding")
coded_speeches   <- read.csv(file.path(coding_dir, "llm_speeches.csv"),
                             stringsAsFactors = FALSE)
coded_statements <- read.csv(file.path(coding_dir, "llm_statements.csv"),
                             stringsAsFactors = FALSE)

win_speeches   <- coded_speeches[coded_speeches$set == "window", ]
win_statements <- coded_statements[coded_statements$set == "window", ]
win_speeches$window <- factor(win_speeches$window, levels = windows$window)

n_coded          <- nrow(win_speeches)
n_coded_members  <- length(unique(win_speeches$bioGuideId))
n_statements     <- nrow(win_statements)
n_no_statement   <- sum(win_speeches$n_statements == 0)
n_batches        <- length(unique(win_speeches$coding_batch))
n_validation     <- sum(coded_speeches$set == "validation")
n_human_coding   <- n_validation + sum(win_speeches$in_human_coding)

# Table: the coded sample by debate
tab_sample <- do.call(rbind, lapply(split(win_speeches, win_speeches$window),
  function(d) data.frame(
    Debate      = as.character(d$window[1]),
    Speeches    = nrow(d),
    Democrats   = sum(d$party == "D"),
    Republicans = sum(d$party == "R"),
    House       = sum(d$section == "House"),
    Senate      = sum(d$section == "Senate"),
    Extensions  = sum(d$section == "Extensions"),
    Members     = length(unique(d$bioGuideId)),
    `Median words` = median(d$words),
    check.names = FALSE)))
fmt_date <- function(d) paste0(format(d, "%b "), as.integer(format(d, "%d")),
                               format(d, ", %Y"))
tab_sample$Period <- paste(fmt_date(windows$start), "to", fmt_date(windows$end))[
  match(tab_sample$Debate, windows$window)]
tab_sample <- tab_sample[, c("Debate", "Period", setdiff(names(tab_sample),
                                                         c("Debate", "Period")))]
rownames(tab_sample) <- NULL

# Table: the concepts in the codebook, by belief tier
cb_lines <- readLines(file.path("codebook", "codebook-v0.5.md"), encoding = "UTF-8")
cb_rows  <- grep("^\\| \\*\\*(DC|PC|SC)[0-9]+", cb_lines, value = TRUE)
tab_concepts <- data.frame(
  ID = sub("^\\| \\*\\*((DC|PC|SC)[0-9]+).*", "\\1", cb_rows),
  Proposition = trimws(sapply(strsplit(cb_rows, "\\|"), `[`, 3)),
  stringsAsFactors = FALSE)
tab_concepts <- tab_concepts[!duplicated(tab_concepts$ID), ]
# Secondary propositions share the stem "The federal government should
# adopt/keep..." in the codebook; write each one out in full, and drop the
# codebook's bold markup.
tab_concepts$Proposition <- gsub("**", "", tab_concepts$Proposition, fixed = TRUE)
verb_first <- grepl("^\u2026(expand|invest|streamline|fund|promote|require)",
                    tab_concepts$Proposition)
tab_concepts$Proposition <- ifelse(
  verb_first,
  sub("^\u2026", "The federal government should ", tab_concepts$Proposition),
  sub("^\u2026", "The federal government should adopt or keep ",
      tab_concepts$Proposition))
tab_concepts$Tier <- c(DC = "Deep core", PC = "Policy core", SC = "Secondary")[
  substr(tab_concepts$ID, 1, 2)]
tab_concepts <- tab_concepts[, c("Tier", "ID", "Proposition")]
rownames(tab_concepts) <- NULL
n_concepts <- nrow(tab_concepts)
n_tier     <- table(tab_concepts$Tier)

# Number formatting for inline R in the manuscript
fmt <- function(x) format(x, big.mark = ",")

# --- Analysis matrices -------------------------------------------------------
# Built from the LLM codes for the window sample. Information sources are
# coded (output/coding/llm_sources.csv) but not analyzed in this paper.
#
# speech_concept: one row per speech and concept the speech addresses.
#   position = mean intensity of the speech's statements on the concept (-2 to
#   +2; a speech can hold one agree and one disagree statement on a concept,
#   which average toward 0); hedged = any statement on the concept is hedged;
#   both_sides = the speech has an agree and a disagree statement.
concept_ids <- tab_concepts$ID
groups      <- c("window", "party")

sc_key <- paste(win_statements$speech_id, win_statements$concept_id, sep = "\r")
speech_concept <- data.frame(
  speech_id  = tapply(win_statements$speech_id, sc_key, `[`, 1),
  concept_id = tapply(win_statements$concept_id, sc_key, `[`, 1),
  position   = tapply(win_statements$intensity, sc_key, mean),
  hedged     = tapply(win_statements$hedged, sc_key, max),
  both_sides = tapply(win_statements$agree, sc_key,
                      function(a) as.integer(length(unique(a)) > 1)),
  n_statements = tapply(win_statements$intensity, sc_key, length),
  stringsAsFactors = FALSE)
rownames(speech_concept) <- NULL
speech_concept <- merge(
  speech_concept,
  win_speeches[, c("speech_id", "bioGuideId", "window", "party", "section",
                   "speech_focus_climate")],
  by = "speech_id")
speech_concept$concept_id <- factor(speech_concept$concept_id, levels = concept_ids)

# Speech x concept matrix of positions (NA = concept not addressed)
position_matrix <- matrix(
  NA_real_, nrow = nrow(win_speeches), ncol = length(concept_ids),
  dimnames = list(win_speeches$speech_id, concept_ids))
position_matrix[cbind(speech_concept$speech_id,
                      as.character(speech_concept$concept_id))] <-
  speech_concept$position

# belief_summary(): one row per concept x debate x party.
#   salience  = share of the group's speeches that address the concept
#   position  = mean speech-level position; share_agree = share with position > 0
#   dispersion = SD of speech-level positions (NA with fewer than 2 speeches)
#   hedged    = share of speeches addressing the concept with a hedged statement
# focus_only = TRUE limits the sample to speeches whose main subject is
# climate or energy (robustness check).
belief_summary <- function(focus_only = FALSE) {
  sp <- win_speeches
  sc <- speech_concept
  if (focus_only) {
    sp <- sp[sp$speech_focus_climate %in% 1, ]
    sc <- sc[sc$speech_focus_climate %in% 1, ]
  }
  denom <- as.data.frame(table(window = sp$window, party = sp$party),
                         responseName = "n_group", stringsAsFactors = FALSE)
  grid <- merge(denom, data.frame(concept_id = concept_ids), by = NULL)
  agg <- do.call(rbind, lapply(
    split(sc, list(sc$window, sc$party, sc$concept_id), drop = TRUE),
    function(d) data.frame(
      window = as.character(d$window[1]), party = d$party[1],
      concept_id = as.character(d$concept_id[1]),
      n = nrow(d), position = mean(d$position),
      share_agree = mean(d$position > 0),
      dispersion = if (nrow(d) > 1) sd(d$position) else NA_real_,
      hedged = mean(d$hedged), both_sides = mean(d$both_sides),
      stringsAsFactors = FALSE)))
  out <- merge(grid, agg, by = c("window", "party", "concept_id"), all.x = TRUE)
  out$n[is.na(out$n)] <- 0
  out$salience <- out$n / out$n_group
  out$tier <- tab_concepts$Tier[match(out$concept_id, tab_concepts$ID)]
  out$window <- factor(out$window, levels = windows$window)
  out$concept_id <- factor(out$concept_id, levels = concept_ids)
  out <- out[order(out$concept_id, out$window, out$party),
             c("tier", "concept_id", "window", "party", "n_group", "n",
               "salience", "position", "share_agree", "dispersion", "hedged",
               "both_sides")]
  rownames(out) <- NULL
  out
}
beliefs       <- belief_summary()
beliefs_focus <- belief_summary(focus_only = TRUE)

# wide(): debate x party columns for one measure, for tables in the manuscript
wide <- function(d, id, value) {
  col <- paste(d$window, d$party)
  lev <- as.vector(t(outer(windows$window, c("D", "R"), paste)))
  m <- tapply(d[[value]], list(as.character(d[[id]]), factor(col, lev)), `[`, 1)
  m[unique(as.character(d[[id]])), , drop = FALSE]
}

# --- Results: tables, figure, and inline values -------------------------------
# Used by the Results section of the manuscript. All values come from the
# matrices above (LLM codes as coded; the review lists are not applied).

grp_cols <- as.vector(t(outer(windows$window, c("D", "R"), paste)))
grp_labs <- sub(" D$", " (D)", sub(" R$", " (R)", grp_cols))
wkey <- c(CT = "Cap-and-trade", IRA = "IRA", OBBB = "OBBB")
pct  <- function(x) round(100 * x)
f2   <- function(x) sprintf("%.2f", x)
f1   <- function(x) sprintf("%.1f", x)

# Inline lookups: concept, debate key (CT, IRA, OBBB), party
bval <- function(concept, w, p, measure, d = beliefs)
  d[[measure]][d$concept_id == concept & d$window == wkey[[w]] & d$party == p]
sal <- function(concept, w, p) pct(bval(concept, w, p, "salience"))
agr <- function(concept, w, p) pct(bval(concept, w, p, "share_agree"))
pos <- function(concept, w, p) f2(bval(concept, w, p, "position"))
dsp <- function(concept, w, p) f2(bval(concept, w, p, "dispersion"))
hed <- function(concept, w, p) pct(bval(concept, w, p, "hedged"))
bn  <- function(concept, w, p) bval(concept, w, p, "n")

# Statements joined to speech-level debate and party
stmt <- merge(win_statements[, setdiff(names(win_statements), c("window", "party"))],
              win_speeches[, c("speech_id", "window", "party")], by = "speech_id")
stmt$tier <- substr(stmt$concept_id, 1, 2)
stmt$science_concept <- stmt$concept_id %in% c("PC1", "PC2", "PC3")
grp_table <- function(x, fun = mean) {
  m <- tapply(x, list(win_speeches$window, win_speeches$party), fun)
  m
}

stmt_per_speech <- f1(mean(win_speeches$n_statements[win_speeches$n_statements > 0]))
pct_strong   <- pct(mean(abs(stmt$intensity) == 2))
n_hedged     <- sum(stmt$hedged)
pct_hedged   <- f1(100 * mean(stmt$hedged))
hedged_group <- tapply(stmt$hedged, list(stmt$window, stmt$party), function(x) f1(100 * mean(x)))
hedged_sci   <- tapply(stmt$hedged, list(stmt$science_concept, stmt$party),
                       function(x) f1(100 * mean(x)))   # rows FALSE/TRUE
n_both_sides <- sum(speech_concept$both_sides)
n_speech_concept <- nrow(speech_concept)

# Share of each group's statements in each tier
tier_share <- pct(prop.table(table(stmt$tier, factor(paste(stmt$window, stmt$party),
                                                     grp_cols)), 2))
# Share of each group's speeches that address PC1, PC2, or PC3
sci_talk <- pct(grp_table(win_speeches$speech_id %in%
  speech_concept$speech_id[speech_concept$concept_id %in% c("PC1", "PC2", "PC3")]))

# Concepts addressed by >= 10 speeches in each party, and how many of them the
# parties take opposite sides on (sign of the mean position)
min_n <- 10
opposite <- do.call(rbind, lapply(windows$window, function(w) {
  d <- beliefs[beliefs$window == w & beliefs$party == "D" & beliefs$n >= min_n, ]
  r <- beliefs[beliefs$window == w & beliefs$party == "R" & beliefs$n >= min_n, ]
  m <- merge(d, r, by = "concept_id")
  data.frame(window = w, n_both = nrow(m),
             n_opposite = sum(sign(m$position.x) != sign(m$position.y)))
}))
rownames(opposite) <- names(wkey)
# Correlation of the parties' concept salience within each debate
party_cor <- sapply(windows$window, function(w)
  f2(cor(beliefs$salience[beliefs$window == w & beliefs$party == "D"],
         beliefs$salience[beliefs$window == w & beliefs$party == "R"])))
names(party_cor) <- names(wkey)

# Robustness: climate/energy as the main subject of the speech
pct_focus <- pct(tapply(win_speeches$speech_focus_climate %in% 1, win_speeches$window, mean))
names(pct_focus) <- names(wkey)
bf <- merge(beliefs, beliefs_focus, by = c("concept_id", "window", "party"))
cor_focus_sal <- f2(cor(bf$salience.x, bf$salience.y))
cor_focus_pos <- f2(cor(bf$position.x, bf$position.y, use = "complete.obs"))

# Table: salience of each concept (% of speeches) by debate and party
tab_salience <- wide(beliefs, "concept_id", "salience")
tab_salience <- data.frame(ID = rownames(tab_salience),
                           round(100 * tab_salience), check.names = FALSE)
names(tab_salience)[-1] <- grp_labs
rownames(tab_salience) <- NULL

# Table: dispersion (SD of speech-level positions) where a group has at least
# min_n speeches on the concept; concepts with no such cell are dropped
disp <- wide(beliefs, "concept_id", "dispersion")
disp[wide(beliefs, "concept_id", "n") < min_n] <- NA
disp <- disp[rowSums(!is.na(disp)) > 0, , drop = FALSE]
tab_dispersion <- data.frame(ID = rownames(disp),
                             apply(disp, 2, function(x) ifelse(is.na(x), "", f2(x))),
                             check.names = FALSE)
names(tab_dispersion)[-1] <- grp_labs
rownames(tab_dispersion) <- NULL

# Figure: mean position on each concept by debate and party; point area is
# proportional to salience; cells with fewer than 5 speeches are omitted
plot_positions <- function(min_speeches = 5) {
  cols <- c(D = "#2166ac", R = "#b2182b")
  pchs <- c(D = 16, R = 17)
  y <- rev(seq_along(concept_ids))
  op <- par(mfrow = c(1, 3), mar = c(4, 1, 2, 0.5), oma = c(2, 3, 0, 0),
            family = "serif")
  on.exit(par(op))
  for (w in windows$window) {
    plot(NA, xlim = c(-2, 2), ylim = c(0.5, length(y) + 0.5), yaxt = "n",
         xlab = "Mean position", ylab = "", main = w, bty = "l")
    abline(v = 0, col = "grey60", lty = 2)
    abline(h = y, col = "grey92")
    abline(h = c(25.5, 13.5), col = "grey50")
    if (w == windows$window[1])
      axis(2, at = y, labels = concept_ids, las = 1, cex.axis = 0.75, outer = FALSE)
    for (p in c("D", "R")) {
      d <- beliefs[beliefs$window == w & beliefs$party == p &
                     beliefs$n >= min_speeches, ]
      points(d$position, y[match(d$concept_id, concept_ids)], pch = pchs[[p]],
             col = adjustcolor(cols[[p]], 0.8), cex = 0.5 + 3 * sqrt(d$salience))
    }
  }
  par(fig = c(0, 1, 0, 1), oma = c(0, 0, 0, 0), mar = c(0, 0, 0, 0), new = TRUE)
  plot.new()
  legend("bottom", legend = c("Democrats", "Republicans"), pch = pchs,
         col = cols, bty = "n", cex = 0.9, horiz = TRUE)
}

# --- Beliefs and votes --------------------------------------------------------
# Relates members' coded beliefs in a debate to their votes on that debate's
# headline roll calls (output/votes/headline_votes.csv, built by
# scripts/votes_merge.R). Unit: member x headline roll call. The question is
# whether beliefs explain votes beyond party, so every model holds roll call x
# party fixed effects; roll calls on which a party voted as one bloc carry no
# information and drop out.

# Concept polarity: +1 if agreeing is the pro-climate-action position, -1 if
# it is the anti position, 0 if the concept has no clear direction (excluded
# from the indices and the IRT model). Set a priori, then checked against the
# share of each party's members agreeing. Three deep-core values are invoked
# by both sides and set to 0: DC2 (fair burdens; D 100%, R 92% agree), DC3
# (future generations; both 100%), and DC4 (fiscal restraint, coded on either
# side of a bill; D 94%, R 99%). DC6, PC11, SC8, SC9, and SC10 have no
# a priori direction.
polarity <- c(
  DC1 = -1, DC2 = 0, DC3 = 0, DC4 = 0, DC5 = -1, DC6 = 0,
  PC1 = 1, PC2 = 1, PC3 = 1, PC4 = -1, PC5 = 1, PC6 = -1, PC7 = 1, PC8 = 1,
  PC9 = -1, PC10 = 1, PC11 = 0, PC12 = -1,
  SC1 = 1, SC2 = 1, SC3 = 1, SC4 = 1, SC5 = 1, SC6 = 1, SC7 = -1, SC8 = 0,
  SC9 = 0, SC10 = 0, SC11 = 1, SC12 = 1, SC13 = 1)
stopifnot(setequal(names(polarity), concept_ids))

# member_beliefs(): member x debate belief measures from a set of
# speech_concept rows.
#   position on a concept = mean of the member's speech-level positions
#   dc/pc/sc_index = mean polarity-signed position on the tier's directional
#     concepts the member addressed (-2 to +2; NA if none)
#   n_speeches, n_concepts = coded speeches and concepts behind the measures
member_beliefs <- function(sc) {
  key <- paste(sc$bioGuideId, sc$window, sc$concept_id, sep = "\r")
  mc <- data.frame(
    bioGuideId = tapply(sc$bioGuideId, key, `[`, 1),
    window     = tapply(as.character(sc$window), key, `[`, 1),
    concept_id = tapply(as.character(sc$concept_id), key, `[`, 1),
    position   = tapply(sc$position, key, mean),
    stringsAsFactors = FALSE)
  mc$signed <- mc$position * polarity[mc$concept_id]
  mc$signed[polarity[mc$concept_id] == 0] <- NA
  mc$tier <- tolower(substr(mc$concept_id, 1, 2))
  mkey <- paste(mc$bioGuideId, mc$window, sep = "\r")
  out <- data.frame(
    bioGuideId = tapply(mc$bioGuideId, mkey, `[`, 1),
    window     = tapply(mc$window, mkey, `[`, 1),
    n_concepts = tapply(mc$concept_id, mkey, length),
    stringsAsFactors = FALSE)
  for (t in c("dc", "pc", "sc")) {
    idx <- tapply(mc$signed[mc$tier == t], mkey[mc$tier == t], mean, na.rm = TRUE)
    out[[paste0(t, "_index")]] <- as.numeric(idx[rownames(out)])
  }
  out$dcpc_index <- as.numeric(tapply(
    mc$signed[mc$tier != "sc"], mkey[mc$tier != "sc"], mean, na.rm = TRUE)[rownames(out)])
  for (v in grep("_index$", names(out))) out[[v]][is.nan(out[[v]])] <- NA
  attr(out, "member_concept") <- mc
  rownames(out) <- NULL
  out
}

sc_votes <- speech_concept
sc_votes$window <- as.character(sc_votes$window)
mb <- member_beliefs(sc_votes)
mb_concepts <- attr(mb, "member_concept")

# IRT scaling: two-parameter logistic model (mirt) on member x debate
# responses to the directional deep-core and policy-core concepts. Response =
# 1 if the member's mean position on the concept is on the pro-climate-action
# side (the sign of position x polarity), 0 if on the other side; missing if
# not addressed or exactly balanced. Concepts with fewer than irt_min
# responses are dropped. Most members address only a few concepts, so the
# model is fit by MAP with weak priors (slopes lognormal(0, 0.5), intercepts
# normal(0, 2)); without them the slopes run off toward a perfect party
# split. One model pooled across the three debates (one scale); EAP scores,
# higher = more pro-climate-action. Secondary-tier concepts are left out
# because they are closest to the provisions of the bills being voted on; a
# version with all tiers is a robustness check.
irt_min <- 20
irt_matrix <- function(mc, tiers, items = NULL) {
  mc <- mc[mc$tier %in% tiers & !is.na(mc$signed) & mc$signed != 0, ]
  rows <- sort(unique(paste(mc$bioGuideId, mc$window, sep = "\r")))
  m <- matrix(NA_integer_, length(rows), length(concept_ids),
              dimnames = list(rows, concept_ids))
  m[cbind(paste(mc$bioGuideId, mc$window, sep = "\r"), mc$concept_id)] <-
    as.integer(mc$signed > 0)
  if (is.null(items)) {
    items <- concept_ids[colSums(!is.na(m)) >= irt_min &
      apply(m, 2, function(x) length(unique(na.omit(x))) == 2)]
  }
  m <- m[, items, drop = FALSE]
  m[rowSums(!is.na(m)) > 0, , drop = FALSE]
}
fit_irt <- function(m) {
  df <- as.data.frame(m)
  sv <- mirt::mirt(df, 1, itemtype = "2PL", pars = "values")
  pri <- list(c(sv$parnum[sv$name == "a1"], "lnorm", 0, 0.5),
              c(sv$parnum[sv$name == "d"], "norm", 0, 2))
  # mirt's end-of-run check warns that the observed log-likelihood "may still
  # be increasing" when it moves in the third decimal (EM with priors does
  # not maximize it); convergence is checked explicitly instead.
  fit <- withCallingHandlers(
    mirt::mirt(df, 1, itemtype = "2PL", parprior = pri, verbose = FALSE,
               technical = list(NCYCLES = 10000)),
    warning = function(w)
      if (grepl("may still be increasing", conditionMessage(w)))
        invokeRestart("muffleWarning"))
  stopifnot(mirt::extract.mirt(fit, "converged"))
  sc <- mirt::fscores(fit, method = "EAP", full.scores.SE = TRUE)
  list(fit = fit, items = colnames(m),
       scores = data.frame(key = rownames(m), theta = sc[, 1],
                           theta_se = sc[, 2], stringsAsFactors = FALSE))
}
irt_m     <- irt_matrix(mb_concepts, c("dc", "pc"))
irt       <- fit_irt(irt_m)
irt_all_m <- irt_matrix(mb_concepts, c("dc", "pc", "sc"))
irt_all   <- fit_irt(irt_all_m)
irt_items <- data.frame(
  concept_id = colnames(irt_m),
  n = colSums(!is.na(irt_m)),
  share_pro = colMeans(irt_m, na.rm = TRUE),
  discrimination = mirt::coef(irt$fit, simplify = TRUE)$items[, "a1"],
  row.names = NULL)

mb$key <- paste(mb$bioGuideId, mb$window, sep = "\r")
mb$theta     <- irt$scores$theta[match(mb$key, irt$scores$key)]
mb$theta_se  <- irt$scores$theta_se[match(mb$key, irt$scores$key)]
mb$theta_all <- irt_all$scores$theta[match(mb$key, irt_all$scores$key)]

# --- Member x roll call data
votes <- read.csv(file.path("output", "votes", "headline_votes.csv"),
                  stringsAsFactors = FALSE)
votes$coded <- paste(votes$bioguide_id, votes$window) %in%
  paste(win_speeches$bioGuideId, win_speeches$window)
votes$rc_party <- paste(votes$rollcall, votes$party_caucus)

# Prior-Congress Nokken-Poole first dimension (estimated from votes in the
# Congress before the debate, so it does not include the headline votes)
hs <- read.csv(file.path(data_dir, "voteview-nominate", "raw",
                         "HSall_members_2026-09-25.csv"), stringsAsFactors = FALSE)
hs <- hs[hs$chamber %in% c("House", "Senate"), ]
np_prior <- aggregate(nokken_poole_dim1 ~ icpsr + congress, data = hs, FUN = mean)
votes$np_prior <- np_prior$nokken_poole_dim1[
  match(paste(votes$icpsr, votes$congress - 1),
        paste(np_prior$icpsr, np_prior$congress))]

bel_cols <- c("n_concepts", "dc_index", "pc_index", "sc_index", "dcpc_index",
              "theta", "theta_se", "theta_all")
vb_all <- merge(votes[votes$coded, ], mb[, c("bioGuideId", "window", bel_cols)],
                by.x = c("bioguide_id", "window"), by.y = c("bioGuideId", "window"),
                all.x = TRUE)
vb_all$dem <- as.integer(vb_all$party_caucus == "D")

# Votes opposed as too weak (vote_reason = "too_weak"; see
# scripts/votes_merge.R) are neither pro- nor anti-climate votes in the usual
# sense. Main models drop them (vb). Robustness: count them as pro-climate
# votes (vb_recode) or as cast (vb_all, i.e., as anti-climate defections).
vb <- vb_all[vb_all$vote_reason != "too_weak", ]
vb_recode <- vb_all
tw <- vb_recode$vote_reason == "too_weak"
vb_recode$pro_vote[tw] <- 1L
vb_recode$defect[tw]   <- 0L

# Pre-vote beliefs (robustness): measures rebuilt for each roll call from the
# member's speeches in the debate window dated before the vote. IRT scores use
# the item parameters of the main model.
prevote_beliefs <- function(rc) {
  d <- as.Date(votes$date[votes$rollcall == rc][1])
  w <- votes$window[votes$rollcall == rc][1]
  sc <- sc_votes[sc_votes$window == w &
                 sc_votes$speech_id %in% win_speeches$speech_id[win_speeches$date < d], ]
  if (nrow(sc) == 0) return(NULL)
  b <- member_beliefs(sc)
  m2 <- irt_matrix(attr(b, "member_concept"), c("dc", "pc"), items = irt$items)
  b$theta <- NA_real_
  if (nrow(m2) > 0) {
    th <- mirt::fscores(irt$fit, method = "EAP",
                        response.pattern = as.data.frame(m2))[, "F1"]
    b$theta <- th[match(paste(b$bioGuideId, b$window, sep = "\r"), rownames(m2))]
  }
  b$rollcall <- rc
  b[, c("bioGuideId", "rollcall", "pc_index", "dc_index", "dcpc_index", "theta")]
}
pre <- do.call(rbind, lapply(unique(votes$rollcall), prevote_beliefs))
vb_pre <- merge(votes[votes$coded & votes$vote_reason != "too_weak", ], pre, by.x = c("bioguide_id", "rollcall"),
                by.y = c("bioGuideId", "rollcall"))

# --- Models
# Logit of a pro-climate vote with roll call x party fixed effects and standard
# errors clustered by member. Each belief model is compared with the fixed-
# effects-only (party) model on the same observations.
auc <- function(y, p) {
  r <- rank(p); n1 <- sum(y == 1); n0 <- sum(y == 0)
  (sum(r[y == 1]) - n1 * (n1 + 1) / 2) / (n1 * n0)
}
fit_belief <- function(d, x, controls = NULL) {
  d <- d[complete.cases(d[, c("pro_vote", x, controls)]), ]
  # keep roll call x party groups with variation in the outcome
  v <- tapply(d$pro_vote, d$rc_party, function(y) length(unique(y)) > 1)
  d <- d[d$rc_party %in% names(v)[v], ]
  f1 <- as.formula(paste("pro_vote ~", paste(c(x, controls), collapse = " + "),
                         "| rc_party"))
  m1 <- fixest::feglm(f1, data = d, family = binomial, cluster = ~bioguide_id)
  m0 <- if (is.null(controls)) {
    fixest::feglm(pro_vote ~ 1 | rc_party, data = d, family = binomial)
  } else {
    fixest::feglm(as.formula(paste("pro_vote ~", paste(controls, collapse = " + "),
                                   "| rc_party")),
                  data = d, family = binomial, cluster = ~bioguide_id)
  }
  ll1 <- as.numeric(logLik(m1)); ll0 <- as.numeric(logLik(m0))
  data.frame(
    belief = x, controls = paste(controls, collapse = ", "),
    estimate = coef(m1)[[x]], se = fixest::se(m1)[[x]],
    p = fixest::pvalue(m1)[[x]],
    n = nobs(m1), members = length(unique(d$bioguide_id)),
    rollcalls = length(unique(d$rollcall)), defections = sum(d$defect),
    lr = 2 * (ll1 - ll0), lr_p = pchisq(2 * (ll1 - ll0), 1, lower.tail = FALSE),
    auc0 = auc(d$pro_vote, fitted(m0)), auc1 = auc(d$pro_vote, fitted(m1)),
    stringsAsFactors = FALSE)
}
belief_vars <- c("theta", "dcpc_index", "dc_index", "pc_index", "sc_index")
vote_models <- do.call(rbind, lapply(belief_vars, function(x) fit_belief(vb, x)))
vote_models_np <- do.call(rbind, lapply(c("theta", "dcpc_index"), function(x)
  fit_belief(vb, x, controls = "np_prior")))
vote_models_all <- fit_belief(vb, "theta_all")
# Votes opposed as too weak counted as pro-climate, or as cast
vote_models_recode <- do.call(rbind, lapply(c("theta", "dcpc_index"), function(x)
  fit_belief(vb_recode, x)))
vote_models_ascast <- do.call(rbind, lapply(c("theta", "dcpc_index"), function(x)
  fit_belief(vb_all, x)))
vote_models_pre <- do.call(rbind, lapply(c("theta", "dcpc_index", "pc_index"),
                                         function(x) fit_belief(vb_pre, x)))

# Separate belief slopes by party (IRT score)
vote_models_party <- local({
  d <- vb[!is.na(vb$theta), ]
  v <- tapply(d$pro_vote, d$rc_party, function(y) length(unique(y)) > 1)
  d <- d[d$rc_party %in% names(v)[v], ]
  d$theta_D <- d$theta * d$dem
  d$theta_R <- d$theta * (1 - d$dem)
  m <- fixest::feglm(pro_vote ~ theta_D + theta_R | rc_party, data = d,
                     family = binomial, cluster = ~bioguide_id)
  data.frame(term = names(coef(m)), estimate = coef(m), se = fixest::se(m),
             p = fixest::pvalue(m),
             defections = c(sum(d$defect[d$dem == 1]), sum(d$defect[d$dem == 0])),
             row.names = NULL)
})

# Selection: defection on each headline roll call, coded vs. uncoded members
vote_selection <- do.call(rbind, lapply(split(votes, list(votes$rollcall, votes$party_caucus), drop = TRUE),
  function(d) data.frame(
    window = d$window[1], bill = d$bill[1], vote_label = d$vote_label[1],
    date = d$date[1], party = d$party_caucus[1],
    n_coded = sum(d$coded), defect_coded = sum(d$defect[d$coded]),
    too_weak_coded = sum(d$vote_reason[d$coded] == "too_weak"),
    n_uncoded = sum(!d$coded), defect_uncoded = sum(d$defect[!d$coded]),
    stringsAsFactors = FALSE)))
vote_selection <- vote_selection[order(vote_selection$date, vote_selection$vote_label,
                                       vote_selection$party), ]
rownames(vote_selection) <- NULL

# Defectors in the coded sample: belief scores against their party in the
# debate (percentile of theta among the party's coded members in the debate)
mb$party <- win_speeches$party[match(mb$bioGuideId, win_speeches$bioGuideId)]
mb$theta_pctile <- ave(mb$theta, mb$window, mb$party, FUN = function(x)
  ifelse(is.na(x), NA, rank(x, na.last = "keep") / sum(!is.na(x))))
vote_defectors <- merge(vb_all[vb_all$defect == 1,
                               c("window", "bill", "vote_label", "name",
                                 "party_caucus", "state", "bioguide_id",
                                 "vote", "vote_reason")],
                        mb[, c("bioGuideId", "window", "n_concepts", "theta",
                               "theta_pctile", "pc_index", "dc_index")],
                        by.x = c("bioguide_id", "window"),
                        by.y = c("bioGuideId", "window"), all.x = TRUE)
vote_defectors <- vote_defectors[order(vote_defectors$window, vote_defectors$bill,
                                       vote_defectors$party_caucus,
                                       vote_defectors$theta), ]
rownames(vote_defectors) <- NULL

# --- Issue definitions ----------------------------------------------------------
# Issue definitions as weighted bundles of dimensions (Nowlin 2016): a member's
# (micro) definition is the salience weight on each dimension of climate
# change; a party's (collective) definition aggregates its members'. An issue
# definition has two parts: problem dimensions (policy-core concepts: what the
# problem is, how serious, what acting on it costs or gains) and solution
# dimensions (secondary concepts: the instruments). Two steps: (1) which
# dimensions members raise (salience), and (2) what view they take on a
# dimension they raise (position).
#
# Three scopes: the full definition (weights over all problem and solution
# dimensions), problem dimensions only, and solution dimensions only. Each is
# run on the grouped dimensions (main) and on the concepts (check).
dim_map <- c(
  # Problem dimensions
  PC1 = "Science and risk", PC2 = "Science and risk", PC3 = "Science and risk",
  PC4 = "Economic costs", PC12 = "Economic costs",
  PC5 = "Economic opportunity", PC8 = "Economic opportunity",
  PC7 = "Energy security", PC9 = "Energy security", PC11 = "Energy security",
  PC6 = "International action",
  PC10 = "Obstruction",
  # Solution dimensions
  SC1 = "Carbon pricing", SC2 = "Carbon pricing",
  SC3 = "Regulation and standards", SC6 = "Regulation and standards",
  SC13 = "Regulation and standards",
  SC5 = "Clean-energy subsidies",
  SC7 = "Fossil-fuel expansion",
  SC8 = "Nuclear energy",
  SC9 = "Energy R&D",
  SC10 = "Permitting",
  SC4 = "International agreements",
  SC11 = "Adaptation and sinks", SC12 = "Adaptation and sinks")
problem_dims  <- c("Science and risk", "Economic costs", "Economic opportunity",
                   "Energy security", "International action", "Obstruction")
solution_dims <- c("Carbon pricing", "Regulation and standards",
                   "Clean-energy subsidies", "Fossil-fuel expansion",
                   "Nuclear energy", "Energy R&D", "Permitting",
                   "International agreements", "Adaptation and sinks")
dim_levels <- c(problem_dims, solution_dims)
pcsc_ids <- concept_ids[substr(concept_ids, 1, 2) %in% c("PC", "SC")]
stopifnot(setequal(names(dim_map), pcsc_ids),
          setequal(unique(dim_map), dim_levels))

# Positions are signed so that + = the pro-climate-action side (polarity key
# above). Dimensions made up only of concepts without a direction (Nuclear
# energy, Energy R&D, Permitting) use raw agree (+) / disagree (-) instead.
# PC11 (polarity 0) counts for salience in Energy security but not for its
# position.
unit_directional <- function(units, by) {
  conc <- if (by == "dimension") split(names(dim_map), dim_map)[units] else as.list(units)
  sapply(conc, function(k) any(polarity[k] != 0))
}

# All policy-core and secondary statements with member, debate, and party
def_stmt <- stmt[stmt$concept_id %in% pcsc_ids,
                 c("speech_id", "bioGuideId", "window", "party", "concept_id",
                   "intensity")]
def_stmt$window <- as.character(def_stmt$window)
def_stmt$dimension <- dim_map[def_stmt$concept_id]
def_stmt$member <- paste(def_stmt$bioGuideId, def_stmt$window, sep = "\r")
def_stmt$signed <- def_stmt$intensity * polarity[def_stmt$concept_id]
def_stmt$signed[polarity[def_stmt$concept_id] == 0] <- NA

# Micro definitions: member x debate x unit (dimension or concept), from the
# statements on the units in scope.
#   weight   = share of the member's in-scope statements on the unit (sums to
#              1 for each member; members with no in-scope statement have no
#              definition in that scope)
#   mention  = weight > 0
#   position = mean signed intensity of the member's statements on the unit
#              (raw intensity for units without a direction)
micro_definitions <- function(by, units, stmts = def_stmt) {
  s <- stmts[stmts[[by]] %in% units, ]
  s$unit <- factor(s[[by]], levels = units)
  mem <- unique(s[, c("member", "bioGuideId", "window", "party")])
  cnt <- as.data.frame(table(member = s$member, unit = s$unit),
                       responseName = "n", stringsAsFactors = FALSE)
  cnt <- merge(cnt, mem, by = "member")
  cnt$n_member <- as.numeric(table(s$member)[cnt$member])
  cnt$weight <- cnt$n / cnt$n_member
  cnt$mention <- as.integer(cnt$n > 0)
  dirn <- unit_directional(units, by)
  s$pos <- ifelse(dirn[as.character(s$unit)], s$signed, s$intensity)
  pos <- tapply(s$pos, list(s$member, as.character(s$unit)), mean, na.rm = TRUE)
  cnt$position <- pos[cbind(cnt$member, cnt$unit)]
  cnt$position[is.nan(cnt$position)] <- NA
  cnt$directional <- dirn[cnt$unit]
  cnt$unit <- factor(cnt$unit, levels = units)
  cnt$window <- factor(cnt$window, levels = windows$window)
  cnt[order(cnt$window, cnt$party, cnt$member, cnt$unit), ]
}

# Collective definitions: party x debate (or all members x debate) means of
# the member weights, the share of members mentioning each unit, and the mean
# position among members who mention it.
collective <- function(m, by_party = TRUE) {
  g <- if (by_party) list(m$window, m$party, m$unit) else list(m$window, m$unit)
  key <- do.call(paste, c(lapply(g, as.character), sep = "\r"))
  out <- data.frame(
    window    = tapply(as.character(m$window), key, `[`, 1),
    party     = if (by_party) tapply(m$party, key, `[`, 1) else "All",
    unit      = tapply(as.character(m$unit), key, `[`, 1),
    members   = tapply(m$member, key, length),
    weight    = tapply(m$weight, key, mean),
    mention   = tapply(m$mention, key, mean),
    n_mention = tapply(m$mention, key, sum),
    position  = tapply(m$position, key, mean, na.rm = TRUE),
    directional = tapply(m$directional, key, `[`, 1),
    stringsAsFactors = FALSE)
  out$position[is.nan(out$position)] <- NA
  out$window <- factor(out$window, levels = windows$window)
  out$unit <- factor(out$unit, levels = levels(m$unit))
  out <- out[order(out$window, out$party, out$unit), ]
  rownames(out) <- NULL
  out
}

# Attention overlap: sum over units of min(weight_D, weight_R), the share of
# attention the two parties give to the same units (0 = nothing in common,
# 1 = identical definitions).
overlap <- function(cp) {
  sapply(windows$window, function(w) {
    sum(pmin(cp$weight[cp$window == w & cp$party == "D"],
             cp$weight[cp$window == w & cp$party == "R"]))
  })
}

# Bootstrap: members resampled within party x debate. Returns replicate
# matrices for the party weights and mention shares (rows in the order of
# collective()), overlap, and any extra statistic of the resampled members.
boot_definitions <- function(m, B, extra = NULL, seed = 20261208) {
  set.seed(seed)
  grp <- unique(m[, c("member", "window", "party")])
  cells <- split(grp$member, list(grp$window, grp$party), drop = TRUE)
  rows <- split(seq_len(nrow(m)), m$member)
  reps <- lapply(seq_len(B), function(b) {
    draw <- unlist(lapply(cells, function(x) x[sample.int(length(x), replace = TRUE)]),
                   use.names = FALSE)
    mb <- m[unlist(rows[draw], use.names = FALSE), ]
    # repeated draws of a member count as separate members
    mb$member <- rep(paste0(draw, "#", seq_along(draw)), lengths(rows[draw]))
    cp <- collective(mb)
    list(weight = cp$weight, mention = cp$mention, overlap = overlap(cp),
         extra = if (is.null(extra)) NULL else extra(mb))
  })
  list(weight  = sapply(reps, `[[`, "weight"),
       mention = sapply(reps, `[[`, "mention"),
       overlap = sapply(reps, `[[`, "overlap"),
       extra   = if (is.null(extra)) NULL else sapply(reps, `[[`, "extra"))
}
ci <- function(x) quantile(x, c(0.025, 0.975), na.rm = TRUE)

# Typology of units in each debate (step 1 + step 2):
#   one-sided  = fewer than def_min of one party's members mention it
#   contested  = both parties reach def_min, mean positions of opposite sign
#   consensus  = both reach def_min, mean positions of the same sign
#   marginal   = neither party reaches def_min
def_min <- 0.10
typology <- function(cp) {
  out <- do.call(rbind, lapply(windows$window, function(w) {
    d <- cp[cp$window == w & cp$party == "D", ]
    r <- cp[cp$window == w & cp$party == "R", ]
    type <- ifelse(d$mention < def_min & r$mention < def_min, "marginal",
            ifelse(d$mention < def_min | r$mention < def_min, "one-sided",
            ifelse(sign(d$position) != sign(r$position), "contested",
                   "consensus")))
    data.frame(window = w, unit = d$unit, directional = d$directional,
               mention_d = d$mention, mention_r = r$mention,
               position_d = d$position, position_r = r$position,
               salience_gap = d$mention - r$mention,
               position_gap = d$position - r$position, type = type,
               owner = ifelse(type == "one-sided",
                              ifelse(d$mention >= def_min, "D", "R"), NA),
               stringsAsFactors = FALSE)
  }))
  out$window <- factor(out$window, levels = windows$window)
  rownames(out) <- NULL
  out
}

# issue_definitions(): everything for one scope and unit type.
issue_definitions <- function(by, units, B) {
  m  <- micro_definitions(by, units)
  cp <- collective(m)
  bt <- boot_definitions(m, B)
  for (v in c("weight", "mention")) {
    q <- apply(bt[[v]], 1, ci)
    cp[[paste0(v, "_lo")]] <- q[1, ]
    cp[[paste0(v, "_hi")]] <- q[2, ]
  }
  gap <- do.call(rbind, lapply(windows$window, function(w) {
    i_d <- which(cp$window == w & cp$party == "D")
    i_r <- which(cp$window == w & cp$party == "R")
    do.call(rbind, lapply(c("weight", "mention"), function(v) {
      q <- apply(bt[[v]][i_d, , drop = FALSE] - bt[[v]][i_r, , drop = FALSE], 1, ci)
      data.frame(window = w, unit = cp$unit[i_d], measure = v,
                 d = cp[[v]][i_d], r = cp[[v]][i_r],
                 gap = cp[[v]][i_d] - cp[[v]][i_r], lo = q[1, ], hi = q[2, ],
                 stringsAsFactors = FALSE)
    }))
  }))
  gap$window <- factor(gap$window, levels = windows$window)
  oq <- apply(bt$overlap, 1, ci)
  list(micro = m, party = cp, all = collective(m, by_party = FALSE), gap = gap,
       overlap = data.frame(window = windows$window, overlap = overlap(cp),
                            lo = oq[1, ], hi = oq[2, ], row.names = NULL),
       types = typology(cp),
       members = length(unique(m$member)))
}

def_full     <- issue_definitions("dimension", dim_levels, B = 1000)
def_problem  <- issue_definitions("dimension", problem_dims, B = 1000)
def_solution <- issue_definitions("dimension", solution_dims, B = 1000)
pc_ids <- pcsc_ids[substr(pcsc_ids, 1, 2) == "PC"]
sc_ids <- pcsc_ids[substr(pcsc_ids, 1, 2) == "SC"]
def_full_conc     <- issue_definitions("concept_id", pcsc_ids, B = 500)
def_problem_conc  <- issue_definitions("concept_id", pc_ids, B = 500)
def_solution_conc <- issue_definitions("concept_id", sc_ids, B = 500)

# Attention overlap by scope (grouped dimensions and concepts)
def_overlap <- do.call(rbind, lapply(
  list(Full = list(def_full, def_full_conc),
       Problem = list(def_problem, def_problem_conc),
       Solution = list(def_solution, def_solution_conc)),
  function(x) data.frame(window = windows$window,
                         dimensions = x[[1]]$overlap$overlap,
                         dim_lo = x[[1]]$overlap$lo, dim_hi = x[[1]]$overlap$hi,
                         concepts = x[[2]]$overlap$overlap,
                         conc_lo = x[[2]]$overlap$lo, conc_hi = x[[2]]$overlap$hi)))
def_overlap$scope <- sub("\\..*", "", rownames(def_overlap))
def_overlap <- def_overlap[, c("scope", setdiff(names(def_overlap), "scope"))]
rownames(def_overlap) <- NULL

# Balance of the two parts: share of each member's full definition given to
# solution dimensions, party x debate mean with bootstrap CI.
solution_share <- function(m) {
  m <- m[m$unit %in% solution_dims, ]
  s <- tapply(m$weight, m$member, sum)
  key <- unique(m[, c("member", "window", "party")])
  key$share <- as.numeric(s[key$member])
  tapply(key$share, list(key$window, key$party), mean)
}
def_balance <- local({
  est <- solution_share(def_full$micro)
  bt <- boot_definitions(def_full$micro, B = 1000,
                         extra = function(mb) as.vector(solution_share(mb)))
  q <- apply(bt$extra, 1, ci)
  data.frame(window = rep(rownames(est), ncol(est)),
             party = rep(colnames(est), each = nrow(est)),
             solution_share = as.vector(est), lo = q[1, ], hi = q[2, ],
             row.names = NULL)
})

# Beliefs -> definitions (ACF): do the deep-core values a member invokes shape
# the weight they give each dimension of their full definition, within party
# and debate? One linear model per unit: weight ~ deep-core values invoked +
# log(number of statements in the definition) | party x debate, SEs clustered
# by member.
#   dcK = 1 if the member's mean position on DC-K is agree. DC2-DC4 are
#   invoked by both parties (see the polarity key), so invoking them is a
#   value emphasis, not a side; DC1 and DC5 agree are the limited-government
#   and Congress-not-agencies positions.
dc_vals  <- c("DC1", "DC2", "DC3", "DC4", "DC5")
dc_agree <- mb_concepts[mb_concepts$tier == "dc" & mb_concepts$position > 0, ]
dc_agree$member <- paste(dc_agree$bioGuideId, dc_agree$window, sep = "\r")
beliefs_definitions <- function(m) {
  mem <- unique(m[, c("member", "bioGuideId", "window", "party", "n_member")])
  for (k in dc_vals)
    mem[[tolower(k)]] <- as.integer(mem$member %in% dc_agree$member[dc_agree$concept_id == k])
  mem$log_n <- log(mem$n_member)
  mem$party_window <- paste(mem$party, mem$window)
  f <- as.formula(paste("weight ~", paste(tolower(dc_vals), collapse = " + "),
                        "+ log_n | party_window"))
  out <- do.call(rbind, lapply(levels(m$unit), function(u) {
    d <- merge(mem, m[m$unit == u, c("member", "weight")], by = "member")
    fit <- fixest::feols(f, data = d, cluster = ~bioGuideId)
    data.frame(unit = u, term = toupper(names(coef(fit))),
               estimate = coef(fit), se = fixest::se(fit),
               p = fixest::pvalue(fit), n = nobs(fit),
               row.names = NULL, stringsAsFactors = FALSE)
  }))
  attr(out, "dc_counts") <- sapply(tolower(dc_vals), function(k)
    tapply(mem[[k]], mem$party, sum))
  out
}
def_beliefs      <- beliefs_definitions(def_full$micro)
def_beliefs_conc <- beliefs_definitions(def_full_conc$micro)

# Robustness: speeches whose main subject is climate or energy. Full
# definitions rebuilt from those speeches only (no bootstrap).
focus_ids <- win_speeches$speech_id[win_speeches$speech_focus_climate %in% 1]
def_focus <- local({
  m  <- micro_definitions("dimension", dim_levels,
                          stmts = def_stmt[def_stmt$speech_id %in% focus_ids, ])
  cp <- collective(m)
  full <- def_full$party
  key <- function(d) paste(d$window, d$party, d$unit)
  list(members = length(unique(m$member)),
       overlap = overlap(cp),
       solution_share = solution_share(m),
       cor_weight = cor(full$weight, cp$weight[match(key(full), key(cp))]),
       types_same = mean(typology(cp)$type == def_full$types$type, na.rm = TRUE))
})

# Table: the dimensions and the concepts in each
tab_dimensions <- data.frame(
  Part = c(rep("Problem", length(problem_dims)), rep("Solution", length(solution_dims))),
  Dimension = dim_levels,
  Concepts = sapply(dim_levels, function(d)
    paste(names(dim_map)[dim_map == d], collapse = ", ")),
  row.names = NULL)

# Table: deep core values and the weight members give each dimension
# (coefficients from beliefs_definitions(); ** p < .01, * p < .05)
stars <- function(p) ifelse(p < .01, "**", ifelse(p < .05, "*", ""))
tab_def_beliefs <- local({
  b <- def_beliefs[def_beliefs$term %in% dc_vals, ]
  cell <- paste0(sprintf("%.2f", b$estimate), stars(b$p))
  m <- tapply(cell, list(factor(b$unit, dim_levels), factor(b$term, dc_vals)), `[`, 1)
  data.frame(Dimension = rownames(m), m, check.names = FALSE, row.names = NULL)
})
n_def_beliefs <- unique(def_beliefs$n)
dc_counts <- attr(def_beliefs, "dc_counts")
n_def_tests <- sum(def_beliefs$term %in% dc_vals)
n_def_sig   <- sum(def_beliefs$term %in% dc_vals & def_beliefs$p < .05)

# Inline values for the issue-definition results. w = debate key (CT, IRA,
# OBBB), p = party, d = dimension name.
dget <- function(d, w, p, v, x = def_full)
  x$party[[v]][x$party$unit == d & x$party$window == wkey[[w]] & x$party$party == p]
dw  <- function(d, w, p, x = def_full) f2(dget(d, w, p, "weight", x))
dm  <- function(d, w, p, x = def_full) pct(dget(d, w, p, "mention", x))
dp  <- function(d, w, p, x = def_full) f1(dget(d, w, p, "position", x))
ov  <- function(scope, w, v = "dimensions")
  f2(def_overlap[[v]][def_overlap$scope == scope & def_overlap$window == wkey[[w]]])
sol <- function(w, p, v = "solution_share")
  f2(def_balance[[v]][def_balance$window == wkey[[w]] & def_balance$party == p])
dtype <- function(d, w)
  def_full$types$type[def_full$types$unit == d & def_full$types$window == wkey[[w]]]
type_n <- table(def_full$types$window, factor(def_full$types$type,
  c("contested", "consensus", "one-sided", "marginal")))
dc_coef <- function(d, k) {
  b <- def_beliefs[def_beliefs$unit == d & def_beliefs$term == k, ]
  f2(b$estimate)
}
dc_se <- function(d, k) f2(def_beliefs$se[def_beliefs$unit == d & def_beliefs$term == k])
n_full_members <- def_full$members

# --- Figures: issue definitions --------------------------------------------------
dim_short <- c(
  "Science and risk" = "Science", "Economic costs" = "Costs",
  "Economic opportunity" = "Opportunity", "Energy security" = "Security",
  "International action" = "Intl. action", "Obstruction" = "Obstruction",
  "Carbon pricing" = "Pricing", "Regulation and standards" = "Regulation",
  "Clean-energy subsidies" = "Subsidies", "Fossil-fuel expansion" = "Fossil",
  "Nuclear energy" = "Nuclear", "Energy R&D" = "R&D", "Permitting" = "Permitting",
  "International agreements" = "Agreements", "Adaptation and sinks" = "Adaptation")
party_cols <- c(D = "#2166ac", R = "#b2182b")
party_pch  <- c(D = 16, R = 17)

# Figure: the parties' issue definitions. Mean member weight on each problem
# and solution dimension by debate and party, with 95% bootstrap intervals.
plot_definitions <- function() {
  cp <- def_full$party
  y <- rev(seq_along(dim_levels))
  op <- par(mfrow = c(1, 3), mar = c(4, 0.5, 2, 0.5), oma = c(2, 11, 0, 0),
            family = "serif")
  on.exit(par(op))
  xmax <- max(cp$weight_hi)
  for (w in windows$window) {
    plot(NA, xlim = c(0, xmax), ylim = c(0.5, length(y) + 0.5), yaxt = "n",
         xlab = "Mean weight", ylab = "", main = w, bty = "l")
    abline(h = y, col = "grey92")
    abline(h = length(solution_dims) + 0.5, col = "grey50")
    if (w == windows$window[1]) {
      axis(2, at = y, labels = dim_levels, las = 1, cex.axis = 0.85)
      mtext(c("Problem", "Solution"), side = 2, line = 10, cex = 0.75,
            font = 3, at = c(mean(y[seq_along(problem_dims)]),
                             mean(y[-seq_along(problem_dims)])))
    }
    for (p in c("D", "R")) {
      d <- cp[cp$window == w & cp$party == p, ]
      yy <- y[match(d$unit, dim_levels)] + ifelse(p == "D", 0.15, -0.15)
      segments(d$weight_lo, yy, d$weight_hi, yy, col = adjustcolor(party_cols[[p]], 0.6))
      points(d$weight, yy, pch = party_pch[[p]], col = party_cols[[p]], cex = 0.9)
    }
  }
  par(fig = c(0, 1, 0, 1), oma = c(0, 0, 0, 0), mar = c(0, 0, 0, 0), new = TRUE)
  plot.new()
  legend("bottom", legend = c("Democrats", "Republicans"), pch = party_pch,
         col = party_cols, bty = "n", cex = 0.9, horiz = TRUE)
}

# Figure: (a) share of each party's definitions given to solution dimensions;
# (b) attention overlap between the parties for the full definition and its
# problem and solution parts. 95% bootstrap intervals.
plot_definition_balance <- function() {
  op <- par(mfrow = c(1, 2), mar = c(4, 4.5, 2.5, 1), family = "serif")
  on.exit(par(op))
  x <- seq_along(windows$window)
  plot(NA, xlim = c(0.6, 3.4), ylim = c(0, 0.8), xaxt = "n", bty = "l",
       xlab = "", ylab = "Share of definition on solution dimensions",
       main = "(a) Solution dimensions")
  axis(1, at = x, labels = windows$window)
  for (p in c("D", "R")) {
    d <- def_balance[def_balance$party == p, ]
    d <- d[match(windows$window, d$window), ]
    xx <- x + ifelse(p == "D", -0.08, 0.08)
    segments(xx, d$lo, xx, d$hi, col = adjustcolor(party_cols[[p]], 0.6))
    lines(xx, d$solution_share, col = party_cols[[p]])
    points(xx, d$solution_share, pch = party_pch[[p]], col = party_cols[[p]])
  }
  legend("topleft", legend = c("Democrats", "Republicans"), pch = party_pch,
         col = party_cols, bty = "n", cex = 0.85)
  scopes <- c("Full", "Problem", "Solution")
  sc_pch <- c(Full = 15, Problem = 1, Solution = 2)
  sc_off <- c(Full = 0, Problem = -0.1, Solution = 0.1)
  plot(NA, xlim = c(0.6, 3.4), ylim = c(0, 1), xaxt = "n", bty = "l",
       xlab = "", ylab = "Attention overlap", main = "(b) Overlap between parties")
  axis(1, at = x, labels = windows$window)
  for (s in scopes) {
    d <- def_overlap[def_overlap$scope == s, ]
    d <- d[match(windows$window, d$window), ]
    xx <- x + sc_off[[s]]
    segments(xx, d$dim_lo, xx, d$dim_hi, col = "grey50")
    lines(xx, d$dimensions, lty = match(s, scopes))
    points(xx, d$dimensions, pch = sc_pch[[s]])
  }
  legend("topleft", legend = c("Full definition", "Problem dimensions",
                               "Solution dimensions"),
         pch = sc_pch, lty = 1:3, bty = "n", cex = 0.85)
}

# Figure: typology of dimensions. Difference between the parties in the share
# of members raising each dimension (step 1) against the difference in their
# mean positions (step 2), by debate. Dimensions that one party never raised
# have no position gap and are omitted.
# spread_labels(): label heights for points at (x, y), pushed apart
# vertically where labels to the right of nearby points would overlap.
spread_labels <- function(x, y, dx = 0.45, dy = 0.22, iter = 100) {
  ly <- y
  for (k in seq_len(iter)) {
    moved <- FALSE
    for (i in seq_along(ly)) for (j in seq_along(ly)) {
      if (i < j && abs(x[i] - x[j]) < dx && abs(ly[i] - ly[j]) < dy) {
        up <- if (ly[i] == ly[j]) i < j else ly[i] > ly[j]
        shift <- (dy - abs(ly[i] - ly[j])) / 2 + 0.005
        ly[i] <- ly[i] + if (up) shift else -shift
        ly[j] <- ly[j] + if (up) -shift else shift
        moved <- TRUE
      }
    }
    if (!moved) break
  }
  ly
}

plot_typology <- function() {
  t <- def_full$types
  t <- t[!is.na(t$position_gap), ]
  type_pch <- c(contested = 16, consensus = 17, "one-sided" = 15, marginal = 1)
  type_col <- function(d) ifelse(d$type == "one-sided",
                                 party_cols[ifelse(is.na(d$owner), "D", d$owner)],
                                 ifelse(d$type == "marginal", "grey60", "black"))
  op <- par(mfrow = c(1, 3), mar = c(4, 1, 2, 0.5), oma = c(2.5, 3.5, 0, 0),
            family = "serif")
  on.exit(par(op))
  ylim <- range(c(t$position_gap, 0)) + c(-0.3, 0.3)
  for (w in windows$window) {
    d <- t[t$window == w, ]
    plot(NA, xlim = c(-1, 1), ylim = ylim, bty = "l", main = w,
         xlab = "Salience gap (D - R)", ylab = "",
         yaxt = if (w == windows$window[1]) "s" else "n")
    abline(h = 0, v = 0, col = "grey70", lty = 2)
    points(d$salience_gap, d$position_gap, pch = type_pch[d$type], col = type_col(d))
    ly <- spread_labels(d$salience_gap, d$position_gap)
    segments(d$salience_gap, d$position_gap, d$salience_gap + 0.03, ly,
             col = ifelse(abs(ly - d$position_gap) > 0.05, "grey70", NA))
    text(d$salience_gap + 0.03, ly, dim_short[as.character(d$unit)],
         pos = 4, offset = 0.2, cex = 0.65, col = "grey25", xpd = NA)
  }
  mtext("Position gap (D - R)", side = 2, outer = TRUE, line = 2, cex = 0.8)
  par(fig = c(0, 1, 0, 1), oma = c(0, 0, 0, 0), mar = c(0, 0, 0, 0), new = TRUE)
  plot.new()
  legend("bottom", legend = c("Contested", "Consensus", "One-sided (D)",
                              "One-sided (R)", "Marginal"),
         pch = c(16, 17, 15, 15, 1),
         col = c("black", "black", party_cols[["D"]], party_cols[["R"]], "grey60"),
         bty = "n", cex = 0.85, horiz = TRUE)
}
