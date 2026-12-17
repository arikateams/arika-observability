output "instance_ids" {
  description = "IDs of provisioned application instances"
  value       = aws_instance.arika[*].id
}

output "public_ips" {
  description = "Public IPs of provisioned application instances"
  value       = aws_instance.arika[*].public_ip
}