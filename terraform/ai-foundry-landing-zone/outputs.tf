output "spoke_vnet_id" {
  description = "Workload spoke VNet resource ID."
  value       = module.spoke_vnet.resource_id
}

output "foundry_resource_id" {
  description = "Microsoft Foundry (AI Services) account resource ID."
  value       = module.foundry.ai_foundry_id
}
