# data-platform-iac

Learning project (roadmap module M1): a small data platform provisioned with infrastructure as code, a containerised Python job, and a CI pipeline. Runs locally on LocalStack (an AWS emulator) first, then moves to a real AWS account.

New to cloud terms? Start with [docs/intro.md](docs/intro.md): what the project is, how the pieces connect, and a glossary.

## Layout

- `src/dataplat/`: an idempotent daily-load job (logical date in, one partition overwritten).
- `tests/`: unit tests with `moto` (in-memory S3).
- `infra/modules/storage/`: bronze/silver/gold buckets (versioned, encrypted, private) and a least-privilege job role.
- `infra/envs/local/`: the environment that points OpenTofu at LocalStack.
- `Dockerfile`: multi-stage, locked deps, non-root.
- `.github/workflows/ci.yml`: lint, test, IaC validate, image build.

## Run it locally

```bash
uv sync
uv run ruff check . && uv run pytest
docker compose up -d
tofu -chdir=infra/envs/local init
tofu -chdir=infra/envs/local plan
tofu -chdir=infra/envs/local apply
AWS_ENDPOINT_URL=http://localhost:4566 AWS_ACCESS_KEY_ID=test AWS_SECRET_ACCESS_KEY=test \
  AWS_DEFAULT_REGION=us-east-1 uv run dataplat --logical-date 2026-12-01 --bucket dataplat-local-bronze
```

## Notes

- OpenTofu is the open-source fork of Terraform and uses the same language and providers, so everything here applies to Terraform too.
- State is local for now (`terraform.tfstate`, git-ignored). The AWS step moves it to a remote, locked backend.
