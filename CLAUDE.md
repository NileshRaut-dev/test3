## How this project goes live

Every merge to the base branch is published at https://test3.metavox.dev by
`.github/workflows/deploy-site.yml`. For that to work:

- A plain website keeps `index.html` at the top of the repository. A project
  with a `build` script in `package.json` must build into `dist`, `build`,
  `out` or `public`, with an `index.html` inside.
- Only static files are served: no server-side code, no database.
- Use relative links to your own files, so the pages also open from a folder.
- Never change anything under `.github/` or `deploy/`, and never put keys,
  tokens or passwords in the repository.
