---
layout: page
title: CLI architecture
---

# CLI architecture

Start with [the executable](https://github.com/irasutoya-tools/irasutoya-cli/blob/master/exe/irasutoya), which loads the CLI and starts
the Thor runner. [`Runner`](https://github.com/irasutoya-tools/irasutoya-cli/blob/master/lib/irasutoya/cli.rb) defines the commands,
their arguments and options, and the output for illustration and category results.

- **Finding pages** starts in
  [`Illustration`](https://github.com/irasutoya-tools/irasutoya-cli/blob/master/lib/irasutoya/cli/illustration.rb).
  Search uses the `irasutoya` gem's search and list parsing, while random
  reads the site's JSONP feed and samples a one-based index using the feed's
  current total. It reuses the first response when index 1 is selected. Feed
  requests have a deadline and a byte limit and share the HTTPS connection
  with the detail request when the origin matches.
- **Categories and browse** use [`Category`](https://github.com/irasutoya-tools/irasutoya-cli/blob/master/lib/irasutoya/cli/category.rb)
  to wrap the gem's category scraper so it fetches pages through the same secure
  fetcher as search.
  [`CategoryCommand`](https://github.com/irasutoya-tools/irasutoya-cli/blob/master/lib/irasutoya/cli/category_command.rb) lists category
  titles and resolves a category title to its illustration links for `browse`,
  which the runner displays through the same pipeline as `search`.
- **Fetching illustration details** is shared by search, random, browse, and download.
  Each validates the initial URL with
  [`PageUrl`](https://github.com/irasutoya-tools/irasutoya-cli/blob/master/lib/irasutoya/cli/page_url.rb)
  before calling
  [`DetailPageFetch`](https://github.com/irasutoya-tools/irasutoya-cli/blob/master/lib/irasutoya/cli/detail_page_fetch.rb).
  That module applies the CLI's fetch and parser overrides to the individual
  gem link. [`HtmlPage`](https://github.com/irasutoya-tools/irasutoya-cli/blob/master/lib/irasutoya/cli/html_page.rb)
  fetches the HTML and resolves relative image URLs against the final page
  URL. [`DetailPageParser`](https://github.com/irasutoya-tools/irasutoya-cli/blob/master/lib/irasutoya/cli/detail_page_parser.rb)
  removes image elements without a `src` before the gem parses the page.
- **Output and previews** are mixed into the runner from
  [`ResultPresenter`](https://github.com/irasutoya-tools/irasutoya-cli/blob/master/lib/irasutoya/cli/result_presenter.rb). JSON Lines
  output takes an early return, while text output can include previews when
  standard output is a terminal. [`Preview`](https://github.com/irasutoya-tools/irasutoya-cli/blob/master/lib/irasutoya/cli/preview.rb)
  selects the rendering path and uses
  [`PreviewPNG`](https://github.com/irasutoya-tools/irasutoya-cli/blob/master/lib/irasutoya/cli/preview_png.rb) to decode PNG data for
  ANSI rendering.
- **Downloading** starts in
  [`DownloadCommand`](https://github.com/irasutoya-tools/irasutoya-cli/blob/master/lib/irasutoya/cli/download_command.rb), which
  validates the `--output`/`--input` options and then either downloads one
  `PAGE_URL` or iterates a URL list from
  [`DownloadList`](https://github.com/irasutoya-tools/irasutoya-cli/blob/master/lib/irasutoya/cli/download_list.rb). Each page goes to
  [`Download`](https://github.com/irasutoya-tools/irasutoya-cli/blob/master/lib/irasutoya/cli/download.rb), which validates the
  illustration page URL, fetches its image URLs, and saves each image
  through a temporary file and a hard link that avoids overwriting an
  existing file.
- **Image transfers** for both previews and downloads go through
  [`ImageTransfer`](https://github.com/irasutoya-tools/irasutoya-cli/blob/master/lib/irasutoya/cli/image_transfer.rb), which streams
  HTTPS responses and manages connections and redirects.

For examples of how each path is exercised, see the
[command specs](https://github.com/irasutoya-tools/irasutoya-cli/blob/master/spec/irasutoya/cli_spec.rb),
[JSON Lines specs](https://github.com/irasutoya-tools/irasutoya-cli/blob/master/spec/irasutoya/jsonl_spec.rb),
[preview specs](https://github.com/irasutoya-tools/irasutoya-cli/blob/master/spec/irasutoya/ansi_preview_spec.rb), and
[download specs](https://github.com/irasutoya-tools/irasutoya-cli/blob/master/spec/irasutoya/download_spec.rb).
