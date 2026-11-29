# Azure deployment

The Azure deployment is defined with Bicep and applied by GitHub Actions using
OpenID Connect (OIDC). Shared App Service plan provisioning is isolated from
routine Web App deployments so their ownership boundaries remain explicit. No
publish profile or long-lived Azure client secret is used by the deployment
workflows.

## Deployment architecture

| Concern | Owner |
| --- | --- |
| Application and bootstrap resource groups | `infra/bootstrap/main.bicep` |
| GitHub deployment identity, federated credential, and RBAC | `infra/bootstrap/` |
| Initial shared App Service plan | `infra/platform.bicep` through `.github/workflows/provision-azure-platform.yml` |
| Current App Service plan SKU | Azure operational state |
| Production and test Web Apps | `infra/main.bicep` with environment parameter files |
| App Settings, Easy Auth, and publishing policies | `infra/main.bicep` |
| Container build and GHCR publication | GitHub Actions |
| Microsoft Entra application registration | `scripts/configure_azure_easy_auth.sh` |
| SQLite data | Database download and restore scripts |

The application resource-group deployment is incremental.
`infra/prod.bicepparam` selects the production Web App, while
`infra/test.bicepparam` selects the test Web App. Each deployment updates its
selected app and leaves the other app untouched. `infra/main.bicep` references
the shared App Service plan as an existing resource. It reads the current tier
to configure tier-dependent Web App settings but does not update the plan or
its SKU.

Resource names and non-secret deployment choices are centralized in
`infra/deployment.config.json`. Secure values are passed from encrypted GitHub
Actions secrets and do not appear in the Bicep or parameter files.

## Supported onboarding scenarios

The automated setup currently supports brownfield adoption: a new GitHub
repository can take over deployment of an existing production Web App whose
Easy Auth and application settings are already configured. Completely
greenfield setup is not yet supported because `scripts/bootstrap-azure.sh`
imports authentication values from that existing production app.

Before adopting an environment:

- create the GitHub repository and push its default deployment branch
- authenticate the Azure and GitHub CLIs with accounts allowed to manage the
  subscription, application registration, and repository configuration
- review `infra/deployment.config.json`; its names must match the Azure
  resources being adopted
- remember that production and test Web App names are globally unique in Azure
- ensure the GHCR container package is publicly readable before expecting App
  Service to start the deployed container

Commands and automatic production triggers in this repository assume the
`main` branch and the current default resource names. If the deployment branch
changes, update the production workflow's branch filter, set
`AZURE_DEPLOYMENT_BRANCH` accordingly, and change the `--ref` examples in this
guide.

## One-time Azure and GitHub trust

`scripts/bootstrap-azure.sh` establishes the one-time deployment boundary. It:

- deploys the bootstrap and application resource groups through Bicep
- creates the user-assigned managed identity used by GitHub Actions
- creates the branch-scoped GitHub OIDC federated credential
- grants that identity Contributor access to the application resource group
- copies the existing application authentication values into encrypted GitHub
  Actions secrets without printing them
- records the Azure and application identifiers used by the workflows

The script is idempotent and can be rerun when repository configuration must be
reconciled:

```bash
./scripts/bootstrap-azure.sh
```

It requires authenticated Azure and GitHub CLIs. The script does not deploy or
update either Web App; the environment workflows perform those deployments.
The managed identity contains one fixed-name branch credential. Bootstrapping a
different repository against the same identity replaces that credential's OIDC
subject, so the previously connected repository should no longer be treated as
an authorized deployment source.

## First-time brownfield adoption

Use this order when connecting a new GitHub repository to an existing Azure
deployment:

1. Push the repository to its deployment branch. The initial production
   workflow runs its checks but skips deployment until bootstrap is complete.
2. Run `./scripts/bootstrap-azure.sh` to establish repository-specific OIDC
   trust and populate GitHub Actions configuration.
3. Run the platform workflow with `whatIf`; the existing plan should produce no
   creation or SKU change.
4. Run the production workflow with `whatIf` and review the proposed adoption.
5. Run the production workflow with `create` to publish the repository image
   and reconcile the existing production Web App.
6. Optionally preview and deploy the test Web App.
7. Verify the live site, authentication, and database access.

Do not use this sequence for a subscription with no existing production Web
App. That greenfield path requires a separate trust bootstrap, new signing
keys, Easy Auth initialization, and initial GHCR package setup.

## Platform workflow

`.github/workflows/provision-azure-platform.yml` is a manual workflow for
initial App Service plan provisioning. It applies `infra/platform.bicep` with
`infra/platform.bicepparam` and offers two operations:

- `whatIf` previews whether the plan would be created and is the default
- `create` creates an F1 Linux App Service plan only when it does not exist

The plan resource uses a create-only declaration. If the named plan already
exists, the workflow leaves all of its properties unchanged.

After the workflow has been committed to the deployment branch, preview it
with:

```bash
gh workflow run provision-azure-platform.yml --ref main -f operation=whatIf
```

Provision a missing plan with:

```bash
gh workflow run provision-azure-platform.yml --ref main -f operation=create
```

An adopted brownfield environment already has a running Web App and therefore
an existing plan. It does not need a platform `create` run; an optional
`whatIf` run can verify the workflow, OIDC login, and expected no-change result.
Use `create` when the application resource group has been prepared but the
shared plan is missing, before deploying either Web App.

## Production workflow

`.github/workflows/deploy-azure-production.yml` runs automatically for relevant
pushes to `main`. It:

1. runs the repository checks
2. builds the container image
3. publishes an immutable commit-SHA tag to GHCR
4. signs in to Azure through OIDC
5. applies `infra/main.bicep` with `infra/prod.bicepparam`

The workflow can also be invoked manually. Preview the Azure changes without
building or deploying an image:

```bash
gh workflow run deploy-azure-production.yml --ref main -f operation=whatIf
```

Build the image and deploy production explicitly with:

```bash
gh workflow run deploy-azure-production.yml --ref main -f operation=create
```

## Test workflow

`.github/workflows/deploy-azure-test.yml` is manual. The test Web App is a
restore and infrastructure-validation environment rather than an automatically
updated staging tier. It shares the App Service plan with production and should
normally remain stopped when unused.

```bash
gh workflow run deploy-azure-test.yml --ref main -f operation=whatIf
gh workflow run deploy-azure-test.yml --ref main -f operation=create
```

Production deployments do not modify or start the test Web App. A manual test
deployment builds the selected commit and reconciles the test configuration.

## Deployment rollback

A push to `main` that includes application or infrastructure changes triggers a
production image build and deployment. Prefer a pull request so checks and the
complete diff are visible before that deployment begins.

Before a material production change, download a consistent database snapshot
as described in the
[operations guide](operations.md#download-the-live-sqlite-database). If a
merged change must be undone, revert its Git commit and push the revert to
`main`; the production workflow deploys the reverted desired state:

```bash
git switch main
git pull --ff-only
git revert <commit-sha>
git push origin main
```

Treat repository and data recovery separately:

- a Git revert restores repository-controlled application and infrastructure
  configuration
- a Git revert does not restore SQLite data; use a verified database snapshot
  when data rollback is required

The platform workflow is manual and create-only, so merging its definition does
not run it or change an existing plan.

## Authentication values

The workflows use these repository-level GitHub Actions values:

| Kind | Name |
| --- | --- |
| Secret | `AZURE_CLIENT_ID` |
| Secret | `AZURE_TENANT_ID` |
| Secret | `AZURE_SUBSCRIPTION_ID` |
| Secret | `PRODUCTION_ADMIN_EMAIL` |
| Secret | `PRODUCTION_MICROSOFT_PROVIDER_AUTHENTICATION_SECRET` |
| Secret | `PRODUCTION_SECRET_KEY` |
| Secret | `TEST_ADMIN_EMAIL` |
| Secret | `TEST_MICROSOFT_PROVIDER_AUTHENTICATION_SECRET` |
| Secret | `TEST_SECRET_KEY` |
| Variable | `AZURE_RESOURCE_GROUP` |
| Variable | `AZURE_DEPLOYMENT_BRANCH` |
| Variable | `AZURE_BOOTSTRAPPED` |
| Variable | `MICROSOFT_AUTH_CLIENT_ID` |

`scripts/bootstrap-azure.sh` maintains these values during brownfield
bootstrap. `scripts/configure_azure_easy_auth.sh` maintains the Microsoft Entra
client ID, callbacks, administrator identity, and provider secret when the app
registration is created or rotated.

## Container and application configuration

The container starts with:

```text
uv run --no-sync uvicorn app:app --host 0.0.0.0 --port ${PORT:-8000}
```

The GHCR package must be public because App Service pulls it without registry
username or password settings. A newly cloned or republished repository should
confirm the package visibility in GitHub after its first image publication. If
the first production run publishes a private package, the image build can
succeed while the Web App fails to pull and start the container. Change the
package visibility to public and rerun the production workflow with `create`.
Bicep configures persistent `/home` storage and keeps the SQLite database at
`/home/public_goods.db`.

Basic SCM and FTP publishing credentials are disabled. Operational database
scripts authenticate to the Kudu management endpoint with a temporary Azure CLI
bearer token instead of a publish profile.

## Continuous integration

`.github/workflows/ci.yml` runs on pull requests and manual dispatch. The
production and test application workflows call it before any image build or
application-infrastructure action. The platform workflow does not build the
application. The same checks are available locally:

```bash
./scripts/check.sh
```
