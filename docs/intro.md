# Intro: what this project is, and the terms you need

Read this before the hands-on steps. It explains what we're building, why, and the vocabulary used everywhere else in the repo.

## What we're building, in one paragraph

A tiny data platform, built the way real ones are built. We **describe the storage and permissions in code** (OpenTofu files) instead of clicking in a web console, run a small **Python job in a container** that writes one day of data into that storage, and set up **CI** (automatic checks on every push). Everything runs on your laptop against **LocalStack**, a fake AWS, so it costs nothing and you can't break a real account. Later we point the same code at real AWS.

At work a platform team usually does the infrastructure part for you. That's the part this project makes visible.

## The pieces and how they connect

```
 you type commands ──► aws CLI ───────────┐
                                           ├──► LocalStack (fake AWS, in Docker) ──► S3 buckets, IAM roles
 OpenTofu (infra/*.tf) ────────────────────┤
                                           │
 Python job (src/dataplat) ────────────────┘
```

All three talk to the same "AWS", which is LocalStack on `localhost:4566`.

## Glossary

### Cloud basics

- **Cloud provider:** a company that rents you computers, storage and networking over the internet (AWS, Azure, Google Cloud). You pay for what you use and never touch the hardware.
- **Service:** one product inside a cloud provider. AWS has hundreds. Each does one job and has its own API. We use three:
  - **S3 (Simple Storage Service):** file storage. Equivalents: Azure Blob Storage / ADLS, Google Cloud Storage.
  - **IAM (Identity and Access Management):** who is allowed to do what. Users, roles and permission policies live here.
  - **STS (Security Token Service):** hands out short-lived credentials when someone "assumes" a role. IAM defines the role; STS issues the temporary keys to use it.
- **API / endpoint:** every service is reached through web requests to an address (the endpoint). The CLI, OpenTofu and boto3 all just send those requests. Changing the endpoint to `localhost:4566` is how we redirect everything to LocalStack.
- **Region:** the physical location of the data centre (`us-east-1`, `eu-west-1`). Keep storage and compute in the same region: crossing regions costs money and time.
- **Credentials:** an access key ID + secret key (or a temporary token) that prove who you are. LocalStack accepts anything (`test` / `test`).

### Storage

- **Bucket:** a top-level container for files in S3. Think of it as a drive with a globally unique name. You set rules on the whole bucket: who can access it, encryption, versioning.
- **Object:** a file stored in a bucket, plus metadata.
- **Key:** the object's full name, like `events/dt=2026-12-01/part-0000.json` in the bucket `dataplat-local-bronze`. There are **no real folders**: the slashes are part of the name. Tools display them as folders for convenience.
- **Prefix:** the start of a key (`events/dt=2026-12-01/`). Query engines use prefixes as partitions to find and skip data. This is the same idea as the Delta/Parquet table folders you know from work, which sit on exactly this kind of storage.
- **Layout rule:** the bucket names the layer, the first prefix names the table: `<layer bucket>/<table>/dt=<date>/`. Each fact lives in one place, so the layer is never repeated inside the key.
- **Versioning:** the bucket keeps old versions of an object when it's overwritten or deleted, so mistakes can be undone.
- **Encryption at rest:** data is encrypted on disk by the provider. `AES256` means S3 manages the keys; a stricter setup uses keys you control (KMS).
- **Block public access:** a switch that guarantees nothing in the bucket can be made public, even by mistake.
- **Bronze / silver / gold:** the usual lakehouse layers (raw, cleaned, business-ready). Here each is its own bucket.

### Identity and permissions

- **Role:** an identity that a program (not a person) takes on to get permissions. The job "assumes" a role instead of storing keys.
- **Policy:** a JSON document listing allowed actions on resources, for example "may `s3:PutObject` under `events/` in the bronze bucket".
- **Trust policy:** says *who* may assume a role, for example "the container service".
- **Least privilege:** give each workload only the permissions it needs. Our job can write under `events/` in the bronze bucket and nothing else: not other tables, not other layers, and it can't read or list.
- **ARN:** Amazon Resource Name, the unique ID of anything in AWS. Format `arn:aws:<service>:<region>:<account>:<resource>`, for example `arn:aws:iam::000000000000:role/dataplat-local-daily-job`. S3 leaves region and account empty because bucket names are globally unique (`arn:aws:s3:::dataplat-local-bronze`); add `/events/*` to mean the objects under that prefix.
- **Action:** one operation a policy allows, written `service:Operation`: `s3:PutObject` (upload or overwrite; S3 has no "edit"), `s3:GetObject` (read), `s3:DeleteObject`, `s3:ListBucket` (see key names; applies to the bucket ARN, not `/*`). Anything not allowed is denied.

### Tools

- **Docker:** runs software in **containers**, isolated mini-environments with everything the program needs. Docker Desktop on a Mac runs a small Linux VM that hosts them.
- **Image vs. container:** an image is the packaged recipe (built from a `Dockerfile`); a container is a running copy of it.
- **Docker Compose:** starts containers from a config file (`docker-compose.yml`) so you don't retype long `docker run` commands.
- **LocalStack:** a container that imitates AWS services on your laptop. `SERVICES: s3,iam,sts` in our compose file starts only those three; the rest show as `disabled` in the health check, on purpose.
- **AWS CLI (`aws`):** the command-line tool to call AWS services. We point it at LocalStack with environment variables: `AWS_ENDPOINT_URL=http://localhost:4566`, fake credentials (`test` / `test`) and a region. (LocalStack's old `awslocal` wrapper did the same thing and is now deprecated.)
- **Environment variable:** a setting attached to one terminal session (`export NAME=value`). AWS tools read `AWS_*` variables to decide where to connect and with which credentials. Gone when the tab closes.
- **Profile:** a named set of AWS settings (region, account, how to log in, optionally an endpoint) in `~/.aws/config`. Switch with `--profile dev` or `export AWS_PROFILE=dev`. This is how you work with several AWS accounts.
- **SSO / IAM Identity Center:** the normal way people log in to AWS at a company. `aws sso login` opens a browser and gives you temporary credentials, so no long-lived keys sit on your laptop.
- **boto3:** the AWS library for Python. Our job uses it to write to S3.

### Python tooling

- **Virtual environment (venv):** a private folder (`.venv/`) holding one project's Python and packages, so projects don't clash. Git-ignored; rebuilt from the lock file anytime.
- **uv:** the tool that manages the venv and dependencies. `pyproject.toml` lists what the project needs, `uv.lock` pins exact versions. `uv sync` creates or updates `.venv/` to match the lock file.
- **`uv run <cmd>`:** runs a command inside the project's venv, without activating it. It syncs first, so if `.venv/` is missing it creates it.
- **Dependency groups:** `dependencies` are needed to run the job (`boto3`); the `dev` group is only for developing (`pytest`, `ruff`, `moto`) and stays out of the container image.
- **Console script:** `[project.scripts]` in `pyproject.toml` turns `dataplat` into a command that calls `load_daily.main()`. That's what `uv run dataplat ...` runs.
- **pytest / moto / ruff:** the test runner; a library that fakes AWS *inside the test process* (no LocalStack, no network); the linter and formatter.

### Infrastructure as code (IaC)

- **IaC:** you write down the infrastructure you want (buckets, roles) in files, and a tool makes reality match. The files are reviewed and versioned like any code, so environments can be rebuilt identically.
- **OpenTofu (`tofu`):** the IaC tool we use, an open-source fork of Terraform. Files end in `.tf`.
- **Provider:** a plugin that teaches OpenTofu how to talk to one platform (here, AWS).
- **Resource:** one thing OpenTofu manages, for example `aws_s3_bucket`. A bucket's settings (versioning, encryption, public access block) are separate resources, which is why one layer is 4 resources.
- **Data source (`data`):** a lookup or calculation OpenTofu reads but never creates, like turning HCL into a policy JSON.
- **Module:** a reusable group of resources (`infra/modules/storage`), like a function.
- **Environment:** one deployment of the modules with its own settings (`infra/envs/local`; later `dev`, `prod`).
- **`init` / `plan` / `apply`:** download providers / show what would change / make the changes.
- **`for_each`:** a loop inside one resource block, making one copy per item (`aws_s3_bucket.layer["bronze"]`, `["silver"]`, ...). Each block has its own loop.
- **Dependency graph:** you never write the order. When one block references another (`aws_s3_bucket.layer[each.key].id`), OpenTofu creates the referenced one first; everything else runs in parallel.
- **Plan symbols:** `+` create, `~` update in place, `-/+` destroy and recreate (some fields can't change after creation, like a bucket name: data is lost), `-` destroy, `<=` read a data source.
- **State:** OpenTofu's record of what it created (`terraform.tfstate`). It's how OpenTofu knows what already exists. It can contain secrets, so it's never committed.
- **Drift:** when reality no longer matches the code, for example because someone changed a bucket by hand. `plan` reveals it.

### Delivery

- **CI (continuous integration):** on every push, a service like GitHub Actions runs lint, tests, `tofu validate` and the image build automatically (`.github/workflows/ci.yml`).
- **CD (continuous delivery/deployment):** promoting the same tested artifact through environments (dev → test → prod), usually with an approval gate before prod.

### The job

- **Logical date:** the date the data belongs to, passed in as a parameter, never "today". Re-running a date or backfilling old dates is then the same operation.
- **Idempotent:** running it twice gives the same result as running it once. The job overwrites exactly one date's partition, so reruns don't duplicate data.

## The learning path through this repo

1. A bucket by hand with the CLI, to see what a bucket, an object and a key are.
2. The same bucket in OpenTofu: `init`, `plan`, `apply`, then read the state file.
3. Cause drift by hand and watch `plan` catch it.
4. The full storage module: three layers, versioning, encryption, public access block.
5. The IAM role and policy: least privilege.
6. Run the Python job against LocalStack.
7. Build the container image and run the job inside it.
8. CI on GitHub Actions.
9. Move to a real AWS account (remote state, real credentials, cost guardrails).
