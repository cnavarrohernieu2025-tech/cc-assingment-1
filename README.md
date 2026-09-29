# Assignment 1 — Containerise and deploy

> Replace every `TODO` and delete this quote block before submitting. The headings below
> map onto the rubric — keeping them makes it hard to lose marks for something you
> actually did. Answer in prose, not bullet fragments.

**Name:** TODO
**Campus:** TODO

## What this is

TODO — two or three sentences. What the application does and what you did to it.

## Build and run it locally

Commands someone else can paste, in order, with no edits beyond a name or a path.

```bash
TODO
```

Expected output:

```
TODO
```

Show the counter surviving a container restart:

```bash
TODO
```

## Configuration

| Variable | Default | What it does |
|:--|:--|:--|
| `GREETING` | | |
| `DATA_DIR` | | |
| `PORT` | | |

## Part B — layers and cache

### B1 — image size

| Build | Base | Stages | Size |
|:--|:--|--:|--:|
| A — single-stage, full base | `python:3.12` | 1 | TODO |
| B — single-stage, slim base | | 1 | TODO |
| C — your `Dockerfile` | | | TODO |

| Step | Saves | What left the image |
|:--|--:|:--|
| A → B | TODO | TODO |
| B → C | TODO | TODO |

Evidence:

```
TODO — paste the output of your own docker image ls / docker history
```

TODO — attribute each of the two differences. Which one did more work, and what is
physically in the layers that disappeared at each step?

TODO — now generalise. Describe an application where the B → C saving would be far larger
than it is here, and say what about that application makes the difference.

### B2 — changing one line of source

TODO — say which line you changed. Paste the build output. Name the layers that were
rebuilt and the ones that came from cache, and explain why, referring to the **order of
instructions** in your Dockerfile.

```
TODO
```

### B3 — making the cache worse

TODO — show the reordered Dockerfile, paste the build output next to the output from B2,
and state the rule you broke in one sentence.

```
TODO
```

## Part C — Azure

The `az` commands you actually ran, in order:

```bash
TODO
```

Which value you passed as a **secure** environment variable, and how you know it is not
readable afterwards:

TODO

Evidence: see `evidence/` — the checklist in `evidence/README.md` says what to capture.
Replace that file with a short index of what you actually captured.

## Before this went to production

TODO — a short, specific paragraph. Not a list of everything you have ever heard about
production. Pick the two or three things that would actually bite this application first,
and say why.

## AI use

TODO — which tools, for what. Required by the course AI policy; acknowledging use does not
affect your grade. Write "None" if you used none.

## Sources

TODO — anything non-trivial you did not write yourself.
## Part B — Reasoning

### B1: Image sizes
- Dockerfile.a (python:3.12, single-stage): 1.62 GB
- Dockerfile.b (python:3.12-slim, single-stage): 223 MB
- Dockerfile (multi-stage, slim): 210 MB

A→B saved ~1.4 GB. This is almost entirely the base OS: python:3.12 ships
a full Debian install with build tools, compilers and dev libraries that
python:3.12-slim doesn't include (see docker history: 679MB, 208MB, 63.7MB
apt-get layers in the full image, absent from slim).

B→C only saved ~13 MB. Multi-stage only helps when the build stage installs
something the final image doesn't need. This project's dependencies are
pure Python / prebuilt wheels, so there's nothing heavy to discard.
Multi-stage would matter much more for a project whose dependencies
compile from source (e.g. numpy, scikit-learn, psycopg2 without wheels),
where the build stage needs gcc/build-essential that can add hundreds
of MB, and the final stage discards all of it.

### B2: Cache reuse
After editing one line in app.py and rebuilding, `COPY requirements.txt .`
and `RUN pip install` stayed CACHED, and only `COPY . .` re-ran (see
evidence/cache-good.txt). Docker's cache invalidates a layer only if its
own inputs changed, so ordering dependency-installation before the app
code copy means a code edit doesn't force a slow reinstall.

### B3: Broken cache order
In Dockerfile.bad, `COPY . .` was moved before `RUN pip install`. Editing
app.py again then invalidated the COPY layer, which invalidated
`pip install` right after it, causing it to actually re-run (2.9s, see
evidence/cache-bad.txt) even though requirements.txt never changed. The
rule broken: order instructions from least- to most-frequently-changing.

