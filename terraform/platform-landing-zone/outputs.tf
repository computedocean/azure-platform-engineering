output "log_analytics_workspace_id" {
  description = "Resource ID of the central Log Analytics workspace. Feed this to the connectivity and security stacks."
  value       = module.management.resource_id
}

output "management_group_resource_ids" {
  description = "Map of ALZ management group names to resource IDs."
  value       = module.alz.management_group_resource_ids
}
