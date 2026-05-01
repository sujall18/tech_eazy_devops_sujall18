# Remote state stores Terraform state in S3 and uses DynamoDB for locking so
# multiple people can't apply simultaneously. Create these resources once before
# running `terraform init`:
#
#   ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
#   BUCKET="techeazy-tfstate-${ACCOUNT_ID}"
#
#   aws s3api create-bucket --bucket "$BUCKET" --region ap-south-1 \
#     --create-bucket-configuration LocationConstraint=ap-south-1
#   aws s3api put-bucket-versioning --bucket "$BUCKET" \
#     --versioning-configuration Status=Enabled
#   aws s3api put-bucket-encryption --bucket "$BUCKET" \
#     --server-side-encryption-configuration \
#     '{"Rules":[{"ApplyServerSideEncryptionByDefault":{"SSEAlgorithm":"AES256"}}]}'
#   aws dynamodb create-table --table-name techeazy-tfstate-lock \
#     --attribute-definitions AttributeName=LockID,AttributeType=S \
#     --key-schema AttributeName=LockID,KeyType=HASH \
#     --billing-mode PAY_PER_REQUEST --region ap-south-1
#
# Then replace <your-account-id> below and run: terraform init

terraform {
  backend "s3" {
    bucket         = "techeazy-tfstate-<your-account-id>"
    key            = "devops/terraform.tfstate"
    region         = "ap-south-1"
    dynamodb_table = "techeazy-tfstate-lock"
    encrypt        = true
  }
}
