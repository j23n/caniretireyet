# Website

Last Monday's website: the landing page, the privacy policy, the terms of use and the support page. Plain HTML and CSS with no build step. `.github/workflows/pages.yml` publishes this folder to GitHub Pages when it changes on `main`, at https://j23n.github.io/caniretireyet/.

| Page | Path |
| --- | --- |
| Landing page | `index.html` |
| Privacy policy | `privacy/index.html` |
| Terms of use | `terms/index.html` |
| Support | `support/index.html` |

- The text pages share `assets/page.css`. The landing page carries its styles inline.
- The app's screens in `images/` are pictures of the US example library, from `make screenshots-us` (App/README.md, "Screenshots"), saved as WebP at twice the size they're shown: 680 pixels wide for an iPhone, 2000 for a Mac window. When a screen changes, take them again.
- The numbers in the landing page's own text are the US example library's, so they agree with the pictures: the last Monday (February 13, 2040, at 51), the small widget, and the brokerage account's balance. All of them are made up. Change them with the pictures.
- The privacy policy describes what the app sends and stores. When the app starts calling a new service (a price source in `Sources/Prices`, say) or keeps data somewhere new, update the policy in the same change.
- Links between pages are relative, so the site works at any path.

To preview, run `python3 -m http.server` in this folder and open http://localhost:8000.
