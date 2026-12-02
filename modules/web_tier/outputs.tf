output "url" {
  value = "http://${aws_lb.this.dns_name}"
}

output "alb_arn_suffix" {
  description = "Used as the LoadBalancer dimension in CloudWatch alarms."
  value       = aws_lb.this.arn_suffix
}

output "asg_name" {
  value = aws_autoscaling_group.app.name
}

output "app_security_group_id" {
  value = aws_security_group.app.id
}
