#!/bin/sh
# Fails if the app's old name is left where it shouldn't be. The app was called Fan Control
# until it became Fanwise (#27). The old name may stay only where ALLOWED below lets it:
# history (the stories, and the release notes in CHANGELOG.md and site/appcast.xml), the
# identifiers that moving users over from the old app needs, and the "formerly" lines that
# keep old searches finding the app. Run by scripts/test.sh.
#
# Checks the text of every tracked or untracked (but not ignored) file, and every path.
set -eu
cd "$(dirname "$0")/.."

# The spaced name also as a shell escapes it (Fan\ Control) and as a URL does (Fan%20Control).
STALE='Fan( |\\ |%20)Control|[Ff]an-[Cc]ontrol|[Ff][Aa][Nn][Cc][Oo][Nn][Tt][Rr][Oo][Ll]'

# One rule per line: a path (a directory ends in /), a tab, and an extended regular expression
# for the text that may stay in it. Text matching the expression is taken out of a line before
# the line is checked, so the rest of the line must still be clean.
ALLOWED='docs/stories/	.*
site/appcast.xml	.*
CHANGELOG.md	formerly Fan Control
CHANGELOG.md	Moving over from Fan Control:
README.md	formerly Fan Control
README.md	Moving over from Fan Control,
README.md	Macs Fan Control
README.md	(system/|/Library/PrivilegedHelperTools/|/Library/LaunchDaemons/)app\.fancontrol\.helper
site/index.html	formerly Fan Control
Sources/FanKit/HelperProtocol.swift	legacyAppIdentifier = "app\.fancontrol\.FanControl"
Sources/FanKit/HelperProtocol.swift	legacyAppName = "Fan Control"
Sources/FanKit/HelperProtocol.swift	legacyHelperLabel = "app\.fancontrol\.helper"
Resources/pkg/postinstall	LEGACY_APP="\$\{3%/\}/Applications/Fan Control\.app"
Resources/pkg/postinstall	LEGACY_APP_ID="app\.fancontrol\.FanControl"
Resources/pkg/postinstall	LEGACY_EXECUTABLE="FanControl"
Resources/pkg/postinstall	LEGACY_LABEL="app\.fancontrol\.helper"'

# CHANGELOG.md's released sections are history: from the first "## [<version>]" heading to the
# link definitions at the end (which point at the current repository).
history="$(grep -n -m 1 '^## \[[0-9]' CHANGELOG.md | cut -d: -f1)"

# Outside a checkout git fails, and so does this check. git grep exits 1 when nothing matches.
paths="$(git ls-files --cached --others --exclude-standard)"
lines="$(git grep --untracked -n -I -E "$STALE" -- . ':!scripts/check-names.sh')" || [ $? -eq 1 ]

stale="$(
    {
        printf '%s\n' "$paths" | grep -E "$STALE" | sed 's/.*/&:0:&/'
        [ -z "$lines" ] || printf '%s\n' "$lines"
    } | STALE="$STALE" ALLOWED="$ALLOWED" awk -v history="${history:-0}" '
        BEGIN {
            # From the environment, since awk -v would read the backslashes as escapes.
            stale = ENVIRON["STALE"]
            rules = split(ENVIRON["ALLOWED"], rule, "\n")
            for (r = 1; r <= rules; r++) {
                tab = index(rule[r], "\t")
                path[r] = substr(rule[r], 1, tab - 1)
                text[r] = substr(rule[r], tab + 1)
            }
        }
        {
            first = index($0, ":")
            file = substr($0, 1, first - 1)
            rest = substr($0, first + 1)
            second = index(rest, ":")
            line = substr(rest, 1, second - 1) + 0
            content = substr(rest, second + 1)
            if (file == "CHANGELOG.md" && history > 0 && line >= history && content !~ /^\[/) next
            for (r = 1; r <= rules; r++) {
                if (file == path[r] || (path[r] ~ /\/$/ && index(file, path[r]) == 1))
                    gsub(text[r], "", content)
            }
            if (content ~ stale) print
        }'
)"

if [ -n "$stale" ]; then
    echo "The old name (Fan Control) is still here; rename it Fanwise, or allow it in scripts/check-names.sh:" >&2
    echo "$stale" >&2
    exit 1
fi
echo "No stale names."
