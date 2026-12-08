# votes_merge.R
# Builds the member x roll-call file for the headline climate votes of each
# debate, used by scripts/analysis.R to relate coded beliefs to votes.
#
# Input:  data/climate-bills/member_votes_climate.csv (copied from the
#         climate-bills corpus, 03-data/climate-bills; see its README.md)
# Output: output/votes/headline_votes.csv, one row per member x headline roll
#         call (all members who voted Yea or Nay, coded or not).
#
# Run from the project root: Rscript scripts/votes_merge.R

# --- Headline roll calls ------------------------------------------------------
# The final vote in each chamber on each debate's headline bills. Cloture
# votes and earlier passage votes are left out so that each member casts at
# most one vote per bill per chamber.
#   pro_yea = TRUE if a Yea is the pro-climate-action position.
# Not included: 119-hjres-61 (NESHAP rule for rubber tire manufacturing, not a
# climate rule) and 119-hjres-210/213 (California nonroad engine waivers,
# September 2026, after the OBBB window).
headline <- data.frame(
  window = c("Cap-and-trade", "Cap-and-trade", "Cap-and-trade",
             "IRA", "IRA", "IRA", "IRA",
             "OBBB", "OBBB", "OBBB", "OBBB"),
  id = c("111-hr-2454", "111-hr-1", "111-hr-1",
         "117-hr-3684", "117-hr-3684", "117-hr-5376", "117-hr-5376",
         "119-hjres-35", "119-hjres-35", "119-hr-1", "119-hr-1"),
  chamber = c("House", "House", "Senate",
              "Senate", "House", "Senate", "House",
              "House", "Senate", "House", "Senate"),
  rollnumber = c(475L, 69L, 64L,
                 314L, 368L, 853L, 867L,
                 51L, 97L, 189L, 372L),
  bill = c("ACES", "ARRA", "ARRA",
           "IIJA", "IIJA", "IRA", "IRA",
           "Methane fee CRA", "Methane fee CRA", "OBBB", "OBBB"),
  vote_label = c("House passage", "House conference report",
                 "Senate conference report",
                 "Senate passage", "House concurrence",
                 "Senate passage", "House concurrence",
                 "House passage", "Senate passage",
                 "House concurrence", "Senate passage"),
  pro_yea = c(TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE,
              FALSE, FALSE, FALSE, FALSE),
  stringsAsFactors = FALSE)

# --- Member votes -------------------------------------------------------------
mv <- read.csv(file.path("data", "climate-bills", "member_votes_climate.csv"),
               stringsAsFactors = FALSE,
               colClasses = c(id = "character"))
mv <- merge(mv, headline, by = c("id", "chamber", "rollnumber"))
stopifnot(nrow(unique(mv[, c("id", "chamber", "rollnumber")])) == nrow(headline))

# Yea/Nay only; independents (Sanders, King) caucus with the Democrats
mv <- mv[mv$vote %in% c("Yea", "Nay"), ]
mv$party_caucus <- ifelse(mv$party == "I", "D", mv$party)
mv$pro_vote <- as.integer((mv$vote == "Yea") == mv$pro_yea)

# Defection: voting against the majority of one's own caucus on the roll call
mv$rollcall <- paste(mv$id, mv$chamber, mv$rollnumber, sep = "_")
grp <- paste(mv$rollcall, mv$party_caucus)
party_pro <- tapply(mv$pro_vote, grp, mean)
mv$party_pro_share <- as.numeric(party_pro[grp])
mv$defect <- as.integer(ifelse(mv$party_pro_share >= 0.5,
                               mv$pro_vote == 0, mv$pro_vote == 1))

# --- Opposed as too weak ---------------------------------------------------------
# Votes against a pro-climate bill cast from the pro-climate side: the member's
# coded speeches in the debate window oppose the bill because it does too
# little (or the wrong thing) on climate. Identified from the coded speeches
# of every coded Democrat who voted against a pro-climate headline bill
# (bill_stance, speech memos, and the speech text), not from belief scores.
# Defectors without a coded speech on the bill keep their vote as cast
# (DeFazio's and Taylor's ARRA nays). These votes are not anti-climate votes,
# so scripts/analysis.R drops them from the main models.
too_weak <- data.frame(
  id          = c("111-hr-2454", "111-hr-2454", "111-hr-2454", "117-hr-3684"),
  chamber     = "House",
  rollnumber  = c(475L, 475L, 475L, 368L),
  bioguide_id = c("K000336", "S000810", "D000191", "P000617"),
  evidence = c(
    "CREC-2009-06-23-pt1-PgH7114-01; CREC-2009-06-24-pt1-PgH7150-5-01; CREC-2009-06-26-pt1-PgH7471-332; CREC-2009-06-26-pt1-PgH7451-4-70",
    "CREC-2009-06-26-pt1-PgH7471-360",
    "CREC-2009-06-26-pt1-PgH7450-3-01",
    "CREC-2021-10-21-pt1-PgH5770-3-08"),
  reason = c(
    "Kucinich: ACES too weak; offsets and allowance banking benefit polluters",
    "Stark: too weak; repeals EPA authority; speculative carbon market",
    "DeFazio: bars EPA greenhouse gas rules; replaces a firm cap with offset derivatives",
    "Pressley (borderline): refuses to pass physical infrastructure alone without the Build Back Better climate and care investments"),
  stringsAsFactors = FALSE)
mv <- merge(mv, too_weak[, c("id", "chamber", "rollnumber", "bioguide_id", "reason")],
            by = c("id", "chamber", "rollnumber", "bioguide_id"), all.x = TRUE)
stopifnot(sum(!is.na(mv$reason)) == nrow(too_weak),
          all(mv$defect[!is.na(mv$reason)] == 1))
mv$vote_reason <- ifelse(is.na(mv$reason), "", "too_weak")
mv$vote_reason_note <- ifelse(is.na(mv$reason), "", mv$reason)

out <- mv[, c("window", "bill", "vote_label", "id", "chamber", "rollnumber",
              "rollcall", "date", "congress", "icpsr", "bioguide_id", "name",
              "party", "party_caucus", "state", "district", "vote", "pro_yea",
              "pro_vote", "party_pro_share", "defect", "vote_reason",
              "vote_reason_note", "nominate_dim1")]
out <- out[order(out$date, out$chamber, out$rollnumber, out$party_caucus,
                 out$name), ]

dir.create(file.path("output", "votes"), showWarnings = FALSE, recursive = TRUE)
write.csv(out, file.path("output", "votes", "headline_votes.csv"),
          row.names = FALSE)

# --- Check against known totals -----------------------------------------------
cat("rows:", nrow(out), "| members:", length(unique(out$bioguide_id)), "\n")
print(aggregate(cbind(yea = vote == "Yea", nay = vote == "Nay", defect) ~
                  bill + vote_label + party_caucus, data = out, FUN = sum))
