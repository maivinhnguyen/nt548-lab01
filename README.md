# NT548 Lab 01 - AWS infrastructure with Terraform and CloudFormation

VPC, public/private subnets, Internet Gateway, NAT Gateway, route tables,
security groups and two EC2 instances, written as modules.

## Prerequisites
AWS CLI v2 (configured), Terraform >= 1.5, OpenSSH, bash (Linux, macOS or WSL).

## Common setup
    export AWS_REGION=ap-southeast-1
    ssh-keygen -t ed25519 -f ~/.ssh/nt548-key
    eval "$(ssh-agent -s)" && ssh-add ~/.ssh/nt548-key
    export MY_IP_CIDR="$(curl -s https://checkip.amazonaws.com)/32"

## Terraform
    cd terraform
    cp terraform.tfvars.example terraform.tfvars   # edit my_ip_cidr
    terraform init
    terraform fmt -check -recursive
    terraform validate
    terraform plan -out tfplan
    terraform apply tfplan
    cd .. && ./tests/run_tests.sh terraform
    terraform -chdir=terraform destroy

## CloudFormation
    aws ec2 import-key-pair --key-name nt548-key --public-key-material fileb://~/.ssh/nt548-key.pub
    BUCKET=nt548-cfn-$(aws sts get-caller-identity --query Account --output text)-$AWS_REGION
    aws s3 mb s3://$BUCKET
    cd cloudformation
    aws cloudformation package --template-file main.yaml --s3-bucket $BUCKET --output-template-file packaged.yaml
    aws cloudformation deploy --template-file packaged.yaml --stack-name nt548-cfn \
      --parameter-overrides MyIpCidr=$MY_IP_CIDR KeyName=nt548-key
    cd ..

Test and clean up:

    ./tests/run_tests.sh cloudformation nt548-cfn
    aws cloudformation delete-stack --stack-name nt548-cfn
    aws cloudformation wait stack-delete-complete --stack-name nt548-cfn
    aws s3 rb s3://$BUCKET --force
    aws ec2 delete-key-pair --key-name nt548-key

## Cost warning
NAT Gateway, public IPv4 addresses and EC2 are billed while they exist.
Destroy everything after each session.
