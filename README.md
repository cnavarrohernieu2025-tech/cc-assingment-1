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
## Part C — Azure Deployment

### Setup
- Resource group: `rg-cc-a1-carlota`, region: `francecentral`
  (the subscription's "Allowed resource deployment regions" policy only
  permits germanywestcentral, polandcentral, spaincentral, francecentral,
  switzerlandnorth — westeurope/northeurope/swedencentral are NOT allowed
  despite what the error message initially suggested)
- Registry: `ccacr927022323` (Basic SKU, admin enabled)
- Had to register two resource providers the first time this subscription
  used them:
- Built on Apple Silicon (arm64), so images had to be rebuilt for ACI with
  `--platform linux/amd64`, otherwise ACI failed with
  `ImageOsTypeNotMatchContainerGroup`.

### Commands used

```bash
# Resource group + registry
az group create -n rg-cc-a1-carlota -l francecentral
az acr create -g rg-cc-a1-carlota -n ccacr927022323 --sku Basic --admin-enabled true

# Build for the right architecture, tag, push
docker build --platform linux/amd64 -t ccacr927022323.azurecr.io/cc-demo:1.0 .
az acr login -n ccacr927022323
docker push ccacr927022323.azurecr.io/cc-demo:1.0

# Credentials
ACR_USER=$(az acr credential show -n ccacr927022323 --query username -o tsv)
ACR_PASS=$(az acr credential show -n ccacr927022323 --query "passwords[0].value" -o tsv)

# Deploy to ACI with a secure env var
az container create -g rg-cc-a1-carlota -n cc-a1 \
  --image ccacr927022323.azurecr.io/cc-demo:1.0 \
  --registry-login-server ccacr927022323.azurecr.io \
  --registry-username $ACR_USER --registry-password $ACR_PASS \
  --ip-address Public --ports 8000 \
  --os-type Linux --cpu 1 --memory 1 \
  --location francecentral \
  --secure-environment-variables GREETING="secret hello"

# Verify
IP=$(az container show -g rg-cc-a1-carlota -n cc-a1 --query ipAddress.ip -o tsv)
curl http://$IP:8000/
curl http://$IP:8000/healthz
az container show -g rg-cc-a1-carlota -n cc-a1 --query "containers[0].environmentVariables"

# Teardown
az group delete -n rg-cc-a1-carlota --yes --no-wait
```

### Results
- Public request to `http://<ip>:8000/` returned the injected greeting
  and the container's hostname.
- `/healthz` returned `{"status": "ok"}`.
- `az container show` confirms the secure env var's value is hidden
  (`"secureValue": null, "value": null`), even though the running app
  clearly has and uses it.
- The `/count` counter does **not** persist in ACI: there's no volume
  mounted, and ACI's filesystem is ephemeral per container instance —
  a redeploy or restart resets it to 0. Persisting it would require
  an Azure File Share volume mounted at `/data`.

### What I'd change for production
- Use managed identity instead of ACR admin credentials, so no
  registry password needs to be generated or stored at all.
- Pin the image by digest rather than a mutable tag.
- Use a production WSGI server (gunicorn) instead of Flask's dev server.
- Store secrets in Azure Key Vault rather than passing them as
  `--secure-environment-variables` on the CLI.
- Mount an Azure File Share for `/data` so the counter survives restarts.
- Add a container health probe/liveness check.

### GenAI acknowledgement
I used Claude to help understand the assignment brief, walk through
Docker and Azure CLI commands step by step, and troubleshoot several
Azure policy/provider registration errors. I ran every command myself,
verified the outputs, and wrote this README based on what I actually
observed on my machine.
