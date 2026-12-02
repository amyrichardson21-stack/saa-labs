output "url" {
  description = "Open this and refresh a few times."
  value       = module.web.url
}

output "asg_name" {
  value = module.web.asg_name
}

output "list_instances_command" {
  value = "aws autoscaling describe-auto-scaling-groups --auto-scaling-group-names ${module.web.asg_name} --query 'AutoScalingGroups[0].Instances[].[InstanceId,AvailabilityZone,LifecycleState,HealthStatus]' --output table"
}
