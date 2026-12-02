output "url" {
  description = "Each page shows the server's AZ and whether it can reach the database."
  value       = module.web.url
}

output "db_endpoint" {
  value = aws_db_instance.this.address
}

output "db_multi_az" {
  value = aws_db_instance.this.multi_az
}

output "failover_command" {
  description = "Forces a Multi-AZ failover: the standby in the other AZ becomes the primary."
  value       = "aws rds reboot-db-instance --db-instance-identifier ${aws_db_instance.this.identifier} --force-failover"
}

output "test_alarm_command" {
  description = "Flips the 5xx alarm to ALARM so you get the email without breaking anything."
  value       = "aws cloudwatch set-alarm-state --alarm-name ${aws_cloudwatch_metric_alarm.alb_5xx.alarm_name} --state-value ALARM --state-reason 'Testing the email alert'"
}

output "backup_now_command" {
  value = var.enable_backup ? "aws backup start-backup-job --backup-vault-name ${aws_backup_vault.this[0].name} --resource-arn ${aws_db_instance.this.arn} --iam-role-arn ${aws_iam_role.backup[0].arn}" : null
}
