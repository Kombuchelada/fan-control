#!/usr/bin/env python3
"""Checks a built copy of the website (the Jekyll output, not site/).

Every internal link, image and #anchor must resolve, and every page needs exactly one h1, a
<title>, a meta description and a canonical URL, with titles and descriptions unique across
pages. Images need an alt attribute (empty is fine for decoration).

    scripts/check-site.py build/site
"""
import os
import posixpath
import re
import sys
from html.parser import HTMLParser
from urllib.parse import unquote, urlsplit

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def setting(key):
    with open(os.path.join(ROOT, "site", "_config.yml"), encoding="utf-8") as f:
        for line in f:
            if line.startswith(key + ":"):
                return line.split(":", 1)[1].strip()
    sys.exit(f"site/_config.yml has no {key}")


SITE_URL = setting("url").rstrip("/") + setting("baseurl").rstrip("/")
BASEURL = setting("baseurl").rstrip("/")


class Page(HTMLParser):
    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.ids, self.links, self.problems = set(), [], []
        self.h1 = 0
        self.title = self.description = self.canonical = None
        self._in_title = False

    def handle_starttag(self, tag, attrs):
        a = dict(attrs)
        if "id" in a:
            self.ids.add(a["id"])
        if tag == "a" and "name" in a:
            self.ids.add(a["name"])
        if tag == "h1":
            self.h1 += 1
        if tag == "title":
            self._in_title, self.title = True, ""
        if tag == "meta" and a.get("name") == "description":
            self.description = a.get("content")
        if tag == "link" and a.get("rel") == "canonical":
            self.canonical = a.get("href")
        if tag == "img" and "alt" not in a:
            self.problems.append(f"image without alt: {a.get('src')}")
        for attr in ("href", "src"):
            if attr in a and tag in ("a", "img", "link", "script"):
                self.links.append(a[attr])
        if tag == "meta" and a.get("property") in ("og:image", "og:url"):
            self.links.append(a.get("content"))

    def handle_endtag(self, tag):
        if tag == "title":
            self._in_title = False

    def handle_data(self, data):
        if self._in_title:
            self.title += data


def target_file(site, page_path, link):
    """The built file a link points at, or None if it leaves the site."""
    parts = urlsplit(link)
    if parts.scheme in ("mailto", "tel", "data", "javascript"):
        return None, None
    if parts.scheme or parts.netloc:
        absolute = f"{parts.scheme}://{parts.netloc}{parts.path}"
        if not absolute.startswith(SITE_URL):
            return None, None
        path = parts.path
    elif parts.path == "":
        return page_path, parts.fragment
    elif parts.path.startswith("/"):
        path = parts.path
    else:
        page_dir = os.path.relpath(os.path.dirname(page_path), site).replace(os.sep, "/")
        url_dir = BASEURL + "/" + ("" if page_dir == "." else page_dir + "/")
        path = posixpath.normpath(posixpath.join(url_dir, parts.path))
    if not path.startswith(BASEURL + "/") and path != BASEURL:
        return "outside", path
    rel = unquote(path[len(BASEURL):]).lstrip("/")
    candidate = os.path.join(site, rel)
    if path.endswith("/") or os.path.isdir(candidate):
        candidate = os.path.join(candidate, "index.html")
    return candidate, parts.fragment


def main():
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    site = os.path.abspath(sys.argv[1])
    pages = {}
    for d, _, files in os.walk(site):
        for name in files:
            if name.endswith(".html"):
                path = os.path.join(d, name)
                page = Page()
                with open(path, encoding="utf-8") as f:
                    page.feed(f.read())
                pages[path] = page

    errors, titles, descriptions = [], {}, {}
    for path, page in sorted(pages.items()):
        rel = os.path.relpath(path, site)
        for p in page.problems:
            errors.append(f"{rel}: {p}")
        if page.h1 != 1:
            errors.append(f"{rel}: {page.h1} h1 elements, expected 1")
        for label, value in (("title", page.title), ("meta description", page.description),
                             ("canonical URL", page.canonical)):
            if not value or not value.strip():
                errors.append(f"{rel}: no {label}")
        titles.setdefault(page.title, []).append(rel)
        descriptions.setdefault(page.description, []).append(rel)
        for link in page.links:
            if link != link.strip() or "\n" in link:
                errors.append(f"{rel}: whitespace in link: {link!r}")
            target, fragment = target_file(site, path, link)
            if target is None:
                continue
            if target == "outside":
                errors.append(f"{rel}: link outside the site's base path: {link}")
            elif not os.path.isfile(target):
                errors.append(f"{rel}: broken link: {link}")
            elif fragment and target.endswith(".html") and fragment not in pages[target].ids:
                errors.append(f"{rel}: no #{fragment} in {os.path.relpath(target, site)}: {link}")
    for kind, seen in (("title", titles), ("meta description", descriptions)):
        for value, where in seen.items():
            if value and len(where) > 1:
                errors.append(f"same {kind} on {', '.join(where)}: {value!r}")

    for e in errors:
        print(e)
    print(f"Checked {len(pages)} pages: {len(errors)} problems")
    sys.exit(1 if errors else 0)


if __name__ == "__main__":
    main()
