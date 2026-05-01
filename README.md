# TechEazy DevOps — EC2 Automation with Terraform

Automates the deployment of a Java web application to AWS EC2 using Terraform.
The pipeline provisions infrastructure, installs dependencies, and runs the app
as a managed systemd service — all from a single `terraform apply`.

---

## Architecture

```
GitHub (main branch)
        |
        v
GitHub Actions CI/CD
  [validate -> plan -> apply]
        |
        v
  AWS ap-south-1
  ┌─────────────────────────────┐
  │  Security Group (HTTP :80)  │
  │  ┌───────────────────────┐  │
  │  │  EC2 t2.micro         │  │
  │  │  Ubuntu 22.04 LTS     │  │
  │  │  IAM Role (SSM +      │  │
  │  │    CloudWatch)        │  │
  │  │                       │  │
  │  │  systemd service      │  │
  │  │  └─ Java 21 App       │  │
  │  └───────────────────────┘  │
  └─────────────────────────────┘
        |
  CloudWatch Alarm (CPU > 80%)
  S3 + DynamoDB (Terraform state)
```

---

## Features

- **Infrastructure as Code** — fully reproducible Terraform configuration
- **Dynamic AMI** — always fetches the latest Ubuntu 22.04 LTS (works in any region)
- **IAM Role** — instance uses SSM Session Manager instead of SSH (no open port 22)
- **Non-root execution** — app runs as a dedicated `appuser` via systemd
- **Auto-restart** — systemd restarts the app on failure
- **Encrypted storage** — EBS volume encrypted with gp3
- **CloudWatch alarm** — alerts on CPU > 80%
- **Remote state** — S3 backend with DynamoDB locking for team safety
- **CI/CD pipeline** — GitHub Actions validates on every PR, applies on merge to main
- **Health check** — deployment script validates the app is responding before finishing
- **Environment stages** — `dev`, `staging`, `prod` with shared variable validation

---

## File Structure

```
.
├── .github/
│   └── workflows/
│       └── terraform.yml      # CI/CD: validate, plan, apply
├── terraform/
│   ├── backend.tf             # S3 remote state + DynamoDB locking
│   ├── main.tf                # EC2, security group, IAM role, CloudWatch
│   ├── variables.tf           # Input variables with validation
│   ├── outputs.tf             # Public IP, DNS, app URL, instance ID
│   └── .terraform.lock.hcl   # Provider version lock
└── scripts/
    └── user_data.sh           # EC2 bootstrap: install, build, run app
```

---

## Prerequisites

- [Terraform](https://developer.hashicorp.com/terraform/downloads) >= 1.7
- [AWS CLI](https://docs.aws.amazon.com/cli/latest/userguide/install-cliv2.html) configured (`aws configure`)
- An AWS account with permissions to create EC2, IAM, S3, DynamoDB, CloudWatch resources

---

## One-Time Setup: Remote State Backend

Create the S3 bucket and DynamoDB table before the first `terraform init`:

```bash
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
BUCKET="techeazy-tfstate-${ACCOUNT_ID}"

# Create versioned, encrypted S3 bucket
aws s3api create-bucket --bucket "$BUCKET" --region ap-south-1 \
  --create-bucket-configuration LocationConstraint=ap-south-1
aws s3api put-bucket-versioning --bucket "$BUCKET" \
  --versioning-configuration Status=Enabled
aws s3api put-bucket-encryption --bucket "$BUCKET" \
  --server-side-encryption-configuration \
  '{"Rules":[{"ApplyServerSideEncryptionByDefault":{"SSEAlgorithm":"AES256"}}]}'

# Create DynamoDB table for state locking
aws dynamodb create-table --table-name techeazy-tfstate-lock \
  --attribute-definitions AttributeName=LockID,AttributeType=S \
  --key-schema AttributeName=LockID,KeyType=HASH \
  --billing-mode PAY_PER_REQUEST --region ap-south-1
```

Then update `terraform/backend.tf` — replace `<your-account-id>` with `$ACCOUNT_ID`.

---

## How to Use

### Deploy

```bash
cd terraform

terraform init
terraform plan -var="stage=dev"
terraform apply -var="stage=dev"
```

Terraform will output the app URL when complete:

```
app_url = "http://13.235.x.x"
```

### View Logs on the Instance

Connect without SSH using SSM Session Manager:

```bash
aws ssm start-session --target <instance-id> --region ap-south-1

# Then on the instance:
sudo journalctl -u techeazy-app -f        # live app logs
sudo tail -f /var/log/app-deploy.log      # deployment log
sudo tail -f /var/log/techeazy-app.log    # app stdout/stderr
```

### Destroy

```bash
terraform destroy -var="stage=dev"
```

---

## CI/CD Pipeline (GitHub Actions)

| Event | Jobs | What happens |
|---|---|---|
| Pull Request to `main` | validate → plan | Format check, validate HCL, run `terraform plan` and post output as PR comment |
| Push to `main` | validate → apply | Same checks, then `terraform apply` to the `prod` environment |

### Required GitHub Secrets

Add these in **Settings → Secrets and variables → Actions**:

| Secret | Description |
|---|---|
| `AWS_ACCESS_KEY_ID` | IAM user access key with EC2/IAM/CloudWatch permissions |
| `AWS_SECRET_ACCESS_KEY` | Corresponding secret key |

### Required GitHub Environment

Create a `prod` environment in **Settings → Environments** to add an approval gate before production applies.

---

## Security Notes

- No inbound SSH (port 22) — use SSM Session Manager instead
- App runs as `appuser` (non-root) via systemd
- EBS root volume is encrypted
- IAM role grants only SSM and CloudWatch permissions (least privilege)
- Terraform state is encrypted at rest in S3

---

## Troubleshooting

**App not responding after deploy**
```bash
# Check service status via SSM
sudo systemctl status techeazy-app
sudo journalctl -u techeazy-app --since "10 minutes ago"
```

**Terraform init fails**
Ensure the S3 bucket and DynamoDB table from the one-time setup exist.
For local development without remote state: `terraform init -backend=false`

**Build failure during bootstrap**
Check `/var/log/app-deploy.log` on the instance via SSM Session Manager.

---

## Cleanup

Remove all AWS resources created by this project:

```bash
terraform destroy -var="stage=dev"
```

For the remote state backend (only when fully done with the project):

```bash
aws s3 rb "s3://techeazy-tfstate-${ACCOUNT_ID}" --force
aws dynamodb delete-table --table-name techeazy-tfstate-lock --region ap-south-1
```
