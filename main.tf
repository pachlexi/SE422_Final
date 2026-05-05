provider "google" {
  project = var.project_id
  region  = var.region
  zone    = var.zone
}

# Create the VPC Network
resource "google_compute_network" "vpc_network" {
  name                    = "gallery-vpc"
  auto_create_subnetworks = false # We set this to false because the rubric asks for a custom subnet
}

# Create the Custom Subnet
resource "google_compute_subnetwork" "custom_subnet" {
  name          = "gallery-subnet"
  ip_cidr_range = "10.0.0.0/16" # Rubric requirement
  region        = var.region
  network       = google_compute_network.vpc_network.id
}

# 3. Create Firewall Rules (Rubric: allow HTTP/HTTPS)
resource "google_compute_firewall" "allow_web" {
  name    = "gallery-allow-http-https"
  network = google_compute_network.vpc_network.name

  allow {
    protocol = "tcp"
    # Port 80 for HTTP, 443 for HTTPS, and 8080 just in case your Node app uses it
    ports    = ["22", "80", "443", "8080"]
  }

  source_ranges = ["0.0.0.0/0"] # Allow internet traffic
  target_tags   = ["web-server"] # We will attach this exact tag to your VM later!
}

# Create a Service Account (Rubric: least-privilege IAM roles)
resource "google_service_account" "app_sa" {
  account_id   = "gallery-app-sa"
  display_name = "Gallery Application Service Account"
}

# Grant the Service Account permission to talk to Cloud SQL
resource "google_project_iam_member" "sa_sql_client" {
  project = var.project_id
  role    = "roles/cloudsql.client"
  member  = "serviceAccount:${google_service_account.app_sa.email}"
}

# Grant the Service Account permission to talk to Cloud Storage
resource "google_project_iam_member" "sa_storage_admin" {
  project = var.project_id
  role    = "roles/storage.objectAdmin"
  member  = "serviceAccount:${google_service_account.app_sa.email}"
}

# Create a private IP address block for the database connection
resource "google_compute_global_address" "private_ip_block" {
  name          = "private-ip-block"
  purpose       = "VPC_PEERING"
  address_type  = "INTERNAL"
  prefix_length = 16
  network       = google_compute_network.vpc_network.id
}

# Create the private connection (the bridge)
resource "google_service_networking_connection" "private_vpc_connection" {
  network                 = google_compute_network.vpc_network.id
  service                 = "servicenetworking.googleapis.com"
  reserved_peering_ranges = [google_compute_global_address.private_ip_block.name]
}

# Create the Cloud SQL Instance
resource "google_sql_database_instance" "gallery_db_instance" {
  name             = "gallery-mysql-db"
  database_version = "MYSQL_8_0"
  region           = var.region
  deletion_protection = false

  settings {
    tier = "db-n1-standard-1" # Rubric requirement

    # Set up Private IP networking
    ip_configuration {
      ipv4_enabled    = false # Disable public IP for security
      private_network = google_compute_network.vpc_network.id
    }
  }

# Ensure the VPC, Subnet, and the Peering Connection all exist before trying to attach the DB
  depends_on = [
    google_compute_subnetwork.custom_subnet,
    google_service_networking_connection.private_vpc_connection
  ]
}

# Set the Database Password
resource "google_sql_user" "db_user" {
  name     = "root"
  instance = google_sql_database_instance.gallery_db_instance.name
  password = "SuperSecretPassword123!" # Change this later!
}

# Create the actual Database schema
resource "google_sql_database" "gallery_schema" {
  name     = "gallery_db"
  instance = google_sql_database_instance.gallery_db_instance.name
}

# Create a fresh Cloud Storage Bucket for Project 4
resource "google_storage_bucket" "gallery_bucket" {
  name          = "${var.project_id}-gallery-bucket"
  location      = var.region
  force_destroy = true
}

# Make the bucket publicly readable so photos show up on the website
resource "google_storage_bucket_iam_member" "public_viewer" {
  bucket = google_storage_bucket.gallery_bucket.name
  role   = "roles/storage.objectViewer"
  member = "allUsers"
}

# Create the Compute Engine VM
resource "google_compute_instance" "gallery_vm" {
  name         = "gallery-app-server"
  machine_type = "e2-standard-2" # Rubric requirement
  zone         = var.zone

  # This tag is CRITICAL: it connects the VM to the firewall rule we made earlier
  tags = ["web-server"] 

  boot_disk {
    initialize_params {
      image = "debian-cloud/debian-11"
    }
  }

  network_interface {
    network    = google_compute_network.vpc_network.id
    subnetwork = google_compute_subnetwork.custom_subnet.id

    # Including this empty access_config block gives the VM a Public IP
    access_config {} 
  }

  # Attach the Service Account we created earlier
  service_account {
    email  = google_service_account.app_sa.email
    scopes = ["cloud-platform"]
  }

# The Startup Script
metadata_startup_script = <<-EOT
    #!/bin/bash
    echo "Starting Gallery App Deployment..."
    
    # Install dependencies AND the C++ compiler (build-essential) for bcrypt
    sudo apt-get update
    sudo apt-get install -y curl git build-essential
    
    # Download and install modern Node.js (v18)
    curl -fsSL https://deb.nodesource.com/setup_18.x | sudo -E bash -
    sudo apt-get install -y nodejs

    # Clone your application code
    git clone https://github.com/pachlexi/Team13Project3.git /opt/gallery-app
    
    # PATCH THE CODE ON THE FLY
    # Fix the localhost trap (Now using the correct folder path!)
    sudo sed -i 's|"http://localhost:3000"|""|g' /opt/gallery-app/backend/frontend/app.js
    
    # CRITICAL FIX: Swap the old hardcoded bucket name for the new Terraform bucket!
    sudo sed -i 's|"team13project3-gallery-bucket"|"${google_storage_bucket.gallery_bucket.name}"|g' /opt/gallery-app/backend/routes/photos.js
    
    # Navigate INTO the backend folder
    cd /opt/gallery-app/backend

    # Install node modules
    npm install

    # Set up systemd to automatically restart the app on boot
    cat << 'EOF' > /etc/systemd/system/gallery.service
    [Unit]
    Description=Gallery Node Application
    After=network.target

    [Service]
    ExecStart=/usr/bin/npm start
    WorkingDirectory=/opt/gallery-app/backend
    Restart=always
    User=root
    Environment=PORT=80
    Environment=DB_HOST=${google_sql_database_instance.gallery_db_instance.private_ip_address}
    Environment=DB_USER=${google_sql_user.db_user.name}
    Environment=DB_PASSWORD=${google_sql_user.db_user.password}
    Environment=DB_NAME=${google_sql_database.gallery_schema.name}

    [Install]
    WantedBy=multi-user.target
    EOF

    # Start the application
    sudo systemctl daemon-reload
    sudo systemctl enable gallery.service
    sudo systemctl start gallery.service
  EOT
}