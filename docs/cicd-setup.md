# CI/CD Setup

GitHub Actions does **not** run OpenTofu itself. It joins our Tailscale network, connects to the **Hetzner runner VM**
over SSH, copies `deploy/` to `~/deploy` on the VM, and runs `tofu` there.

| Event                               | What happens                                                    |
|-------------------------------------|-----------------------------------------------------------------|
| Pull request that changes `deploy/` | `tofu fmt -check`, `init`, `validate`, `plan`. The plan is posted as a PR comment. |
| Push / merge to `main`              | Waits for manual approval, then `tofu init` + `tofu apply`.     |

Workflow file: [`.github/workflows/tofu.yml`](../.github/workflows/tofu.yml)

---

## Tokens and secrets: the full list

There are 8 values in total. 5 go into GitHub, 3 stay on the VM.

### In GitHub (repository secrets)

| Secret               | What it is                                  | Where you get it                          |
|----------------------|---------------------------------------------|-------------------------------------------|
| `TS_OAUTH_CLIENT_ID` | Tailscale OAuth client ID                   | Tailscale admin console ([step 2](#2-tailscale-oauth-client)) |
| `TS_OAUTH_SECRET`    | Tailscale OAuth client secret               | Same place, shown only once               |
| `SSH_PRIVATE_KEY`    | Private SSH key that CI uses to log in      | You create it ([step 3](#3-ssh-key-for-ci)) |
| `SSH_KNOWN_HOSTS`    | The VM's host key                           | `ssh-keyscan` ([step 3](#3-ssh-key-for-ci)) |
| `DEPLOY_HOST`        | `user@tailscale-ip` of the VM, e.g. `root@100.64.0.5` | `tailscale ip -4` on the VM     |

### On the VM only (GitHub never sees these)

| Variable                | What it is                                 | Where you get it                              |
|-------------------------|--------------------------------------------|-----------------------------------------------|
| `HCLOUD_TOKEN`          | Hetzner Cloud API token (Read & Write)     | Hetzner Console -> project -> **Security -> API tokens** |
| `AWS_ACCESS_KEY_ID`     | Hetzner Object Storage key (tofu state)    | Hetzner Console -> project -> **Security -> S3 credentials** |
| `AWS_SECRET_ACCESS_KEY` | Hetzner Object Storage secret              | Same place, shown only once                   |

The names start with `AWS_` because Hetzner Object Storage speaks the S3 protocol. No AWS account is involved.

The workflow also uses `GITHUB_TOKEN` to comment on PRs. GitHub creates that one automatically, nothing to set up.

---

## 1. Prepare the VM

SSH into the VM and install the tools:

```bash
sudo snap install --classic opentofu
curl -fsSL https://get.docker.com | sudo sh
sudo usermod -aG docker $USER      # log out and back in afterwards
```

Check:

```bash
tofu version
rsync --version
docker ps          # must work without sudo
```

Docker is needed because OpenTofu deploys the project's containers onto this same VM:

```hcl
provider "docker" {
  host = "unix:///var/run/docker.sock"
}
```

Now add the three VM tokens to `~/.profile` **not** `~/.bashrc`: CI runs a non-interactive login shell, and `~/.bashrc` is skipped there.

```bash
# ~/.profile
export HCLOUD_TOKEN="..."
export AWS_ACCESS_KEY_ID="..."
export AWS_SECRET_ACCESS_KEY="..."
```

## 2. Tailscale OAuth client

The VM is only reachable on its Tailscale IP. During each job, the GitHub runner joins the tailnet as a temporary
node tagged `tag:ci` and is removed again when the job ends.

1. Tailscale admin console -> **Access controls**. Add this to the policy file (replace `100.x.y.z` with the VM's Tailscale IP):
   ```jsonc
   "tagOwners": { "tag:ci": ["autogroup:admin"] },
   "grants": [
     { "src": ["tag:ci"], "dst": ["100.x.y.z"], "ip": ["tcp:22"] }
   ]
   ```
   If you already allow everything (`"src": ["*"], "dst": ["*"]`), you only need the `tagOwners` line.
2. **Settings -> OAuth clients -> Generate OAuth client**. Scope: **Keys -> Auth Keys: Write**. Tag: `tag:ci`.
3. Copy the client ID and the secret. These are `TS_OAUTH_CLIENT_ID` and `TS_OAUTH_SECRET`.

Do this in order: the tag must exist in the policy file before you can pick it for the OAuth client.

If **Tailscale SSH** (`tailscale up --ssh`) is on, either turn it off on the VM or add an `ssh` rule for `tag:ci`.

## 3. SSH key for CI

On your own machine (connected to Tailscale), create a key that is used only by CI. Use the VM's **Tailscale IP**
everywhere, because that is the address CI connects to:

```bash
ssh-keygen -t ed25519 -N "" -C "github-actions" -f ./gh_deploy_key
ssh-copy-id -i ./gh_deploy_key.pub <user>@<tailscale-ip>
ssh -i ./gh_deploy_key <user>@<tailscale-ip> 'echo ok'      # must print "ok" without a password
ssh-keyscan <tailscale-ip> > ./known_hosts
```

Windows has no `ssh-copy-id`. Use this instead of the second line (works in cmd and PowerShell):

```bat
type gh_deploy_key.pub | ssh <user>@<tailscale-ip> "mkdir -p ~/.ssh && chmod 700 ~/.ssh && cat >> ~/.ssh/authorized_keys && chmod 600 ~/.ssh/authorized_keys"
```

Create the key files outside the repo folder, or delete them right after step 4, so the private key is never committed.

## 4. Add the secrets to GitHub

Repo -> **Settings -> Secrets and variables -> Actions -> New repository secret**, once per secret. Or with the
`gh` CLI:

```bash
gh secret set TS_OAUTH_CLIENT_ID --body "<client-id>"
gh secret set TS_OAUTH_SECRET    --body "<secret>"
gh secret set DEPLOY_HOST        --body "<user>@<tailscale-ip>"
gh secret set SSH_PRIVATE_KEY    < ./gh_deploy_key
gh secret set SSH_KNOWN_HOSTS    < ./known_hosts
```

Then delete the local files: `rm gh_deploy_key gh_deploy_key.pub known_hosts`

## 5. Manual approval

1. Repo -> **Settings -> Environments -> New environment**. Name it exactly `production`.
2. Turn on **Required reviewers** and add the people who may approve an apply.
3. Optional: under **Deployment branches**, choose *Selected branches* -> `main`.

## 6. Test it

1. Open a PR that changes something in `deploy/`. The **plan** job runs and comments the plan on the PR.
2. Merge it. The **apply** job shows *Waiting for review*. A reviewer clicks **Review deployments -> Approve**.
3. To apply by hand: **Actions -> tofu -> Run workflow**. This also needs approval.
|
