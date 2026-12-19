# Ry Optimizer - freeze decision engine (run by daemon.sh on every tick)
# File args: 1 pkgs  2 whitelist  3 prot  4 vis  5 games  6 ps  7 frozen  8 seen  9 media  10 focus
# Variables: now grace start active mode pulse forcenow seenout home
# Output:  G <game-package|->   T <package>   D <package> <pid>   F <package> <pid> <uid>

FILENAME == ARGV[1] { if ($1 != "") third[$1] = $2; next }
FILENAME == ARGV[2] { if ($1 != "" && $1 !~ /^#/) wl[$1] = 1; next }
FILENAME == ARGV[3] { if ($1 != "") prot[$1] = 1; next }
FILENAME == ARGV[4] { if ($1 != "") vis[$1] = 1; next }
FILENAME == ARGV[5] { if ($1 != "" && $1 !~ /^#/) game[$1] = 1; next }
FILENAME == ARGV[6] {
  if ($1 ~ /^[0-9]+$/) {
    b = $2; sub(/:.*/, "", b)
    if (b in third) { run[b] = run[b] " " $1; alive[$1] = 1 }
  }
  next
}
FILENAME == ARGV[7] { if ($1 != "") { fz[$1] = 1; fzp[$1 SUBSEP $2] = 1; fzl[$1] = fzl[$1] " " $2 }; next }
FILENAME == ARGV[8] { if ($1 != "") seen[$1] = $2; next }
FILENAME == ARGV[9] { if ($1 != "") prot[$1] = 1; next }
FILENAME == ARGV[10] { if ($1 != "") focus[$1] = 1; next }

END {
  g = ""
  for (p in vis) seen[p] = now
  # A game counts only when it is really active (resumed), not a leftover window
  for (p in focus) if ((p in game) && g == "") g = p
  # Game still on screen behind a floating window / split screen: keep game mode.
  # Unless the launcher is in front (the game window is just an exit animation).
  if (g == "" && !(home in focus)) for (p in vis) if ((p in game) && g == "") g = p
  print "G", (g == "" ? "-" : g)

  on = active && !pulse && (mode != "game" || g != "")

  for (p in fz) {
    keep = on && !(p in vis) && !(p in wl) && !(p in prot) && (p in run)
    if (!keep) {
      print "T", p; thawed[p] = 1
      if (pulse) seen[p] = now
    } else {
      n = split(fzl[p], a, " ")
      for (i = 1; i <= n; i++) if (!(a[i] in alive)) print "D", p, a[i]
    }
  }

  if (on) {
    gr = (g != "" || forcenow) ? 0 : grace
    for (p in run) {
      if ((p in vis) || (p in wl) || (p in prot) || (p in thawed)) continue
      s = (p in seen) ? seen[p] : start
      if (now - s < gr) continue
      n = split(run[p], a, " ")
      for (i = 1; i <= n; i++) if (!((p SUBSEP a[i]) in fzp)) print "F", p, a[i], third[p]
    }
  }

  printf "" > seenout
  for (p in seen) if ((p in run) || (p in vis)) print p, seen[p] > seenout
}
