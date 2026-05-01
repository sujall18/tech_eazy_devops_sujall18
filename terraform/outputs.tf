output "ec2_public_ip" {
  description = "Public IP of the deployed EC2 instance"
  value       = aws_instance.devops_instance.public_ip
}

output "ec2_instance_id" {
  description = "EC2 instance ID"
  value       = aws_instance.devops_instance.id
}

output "ec2_public_dns" {
  description = "Public DNS name of the EC2 instance"
  value       = aws_instance.devops_instance.public_dns
}

output "app_url" {
  description = "Application URL"
  value       = "http://${aws_instance.devops_instance.public_ip}"
}

output "security_group_id" {
  description = "ID of the HTTP security group"
  value       = aws_security_group.allow_http.id
}

output "ami_id" {
  description = "AMI ID used for this deployment"
  value       = data.aws_ami.ubuntu.id
}
