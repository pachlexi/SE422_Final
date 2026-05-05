output "database_private_ip" {
  description = "The private IP address of the Cloud SQL instance"
  value       = google_sql_database_instance.gallery_db_instance.private_ip_address
}

output "application_public_url" {
  description = "The public URL to access the Gallery application"
  # This grabs the public IP of the VM we just provisioned
  value       = "http://${google_compute_instance.gallery_vm.network_interface[0].access_config[0].nat_ip}"
}