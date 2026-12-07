output "hub_vnet_id" {
  description = "Hub VNet resource ID, for spoke peering."
  value       = module.hub_vnet.resource_id
}

output "private_dns_zone_ids" {
  description = "Map of Private Link DNS zone name => resource ID."
  value       = { for zone, m in module.private_dns : zone => m.resource_id }
}

output "key_vault_id" {
  description = "Hub Key Vault resource ID."
  value       = module.key_vault.resource_id
}
