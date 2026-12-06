#!/bin/sh
# Assembles the source of the GitHub Pages site in one directory: site/, plus the
# repository's assets/, docs/ and CHANGELOG.md, so the site always shows what's on the branch.
# The Pages workflow runs this, then builds the result with Jekyll.
#
#   scripts/stage-site.sh [out-dir]    # default: build/site-src
set -eu
cd "$(dirname "$0")/.."

out=${1:-build/site-src}
case $out in
    "" | / | . | ./ | site | site/) echo "stage-site.sh: refusing to stage into '$out'" >&2; exit 1 ;;
esac

rm -rf "$out"
mkdir -p "$out/assets/app"
cp -R site/. "$out/"

# Screenshots, the icon and (once it's on the branch) the demo GIF.
cp assets/* "$out/assets/app/"

# Copies a Markdown file in as a page. Its first "# " heading becomes the page title, and the
# body is wrapped in {% raw %} so text like Mermaid's {{hexagon}} nodes isn't read as Liquid.
stage_markdown() {
    title=$(awk '/^# /{ sub(/^# +/, ""); print; exit }' "$1" | sed "s/'/''/g")
    mkdir -p "$(dirname "$2")"
    {
        printf -- "---\ntitle: '%s'\nsource_path: %s\n---\n{%% raw %%}\n" "$title" "$1"
        cat "$1"
        printf '\n{%% endraw %%}\n'
    } > "$2"
}

# The engineering write-ups and stories, rendered as pages under /docs/.
if [ -d docs ]; then
    cp -R docs "$out/docs"
    find docs -type f -name '*.md' | while read -r f; do
        stage_markdown "$f" "$out/$f"
    done
fi

# Release notes, rendered at /changelog/.
if [ -f CHANGELOG.md ]; then
    stage_markdown CHANGELOG.md "$out/changelog/index.md"
fi

echo "Staged the site in $out"
