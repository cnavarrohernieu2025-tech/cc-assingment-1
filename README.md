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

## Part B — Reasoning

### B1: Image sizes
- Dockerfile.a (python:3.12, single-stage): 1.62 GB
- Dockerfile.b (python:3.12-slim, single-stage): 223 MB
- Dockerfile (multi-stage, slim): 210 MB

See `evidence/b1-sizes.txt` for the `docker image ls` output and the full
`docker history` for each of the three images.

A→B saved ~1.4 GB. This is almost entirely the base OS: python:3.12 ships
a full Debian install with build tools, compilers and dev libraries that
python:3.12-slim doesn't include (see `evidence/b1-sizes.txt` — the
679MB, 208MB and 63.7MB apt-get layers in the full image are absent
from slim).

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
`evidence/b2-cache.txt`). Docker's cache invalidates a layer only if its
own inputs changed, so ordering dependency-installation before the app
code copy means a code edit doesn't force a slow reinstall.

### B3: Broken cache order
In Dockerfile.bad, `COPY . .` was moved before `RUN pip install`. Editing
app.py again then invalidated the COPY layer, which invalidated
`pip install` right after it, causing it to actually re-run (2.9s, see
`evidence/b3-cache.txt`) even though requirements.txt never changed. The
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
See:
- `evidence/c1-acr.txt` — `az acr repository show-tags`, confirming the
  image is in the registry
- `evidence/c2-aci.txt` — `az container show` output, including the
  public IP and `"provisioningState": "Succeeded"`
- `evidence/c3-request.txt` — `curl` against the public IP, returning
  the injected greeting and the container's hostname
- `evidence/c4-secure-var.txt` — the secure environment variable's
  value reading as `null` in `az container show`, proving it's hidden
  from the control plane even though the running app clearly uses it

The `/count` counter does **not** persist in ACI: there's no volume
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
   ## GenAI acknowledgement
   I used Claude (Anthropic) to help plan the steps, troubleshoot terminal and git issues, and review my work. The builds, outputs and evidence in this repo are my own.
