# SE 4220 Final Project: Cloud Infrastructure Deployment
## Author
Lexi Pachonphai

## Project Objective
This project demonstrates Infrastructure-as-Code (IaC) proficiency by automating the deployment of a full-stack Gallery application on Google Cloud Platform (GCP) using Terraform. The infrastructure dynamically provisions compute, network, and database resources while strictly adhering to DevOps best practices.

## Architecture Overview
The cloud infrastructure consists of the following automated components:

* **VPC Network & Subnet:** A custom VPC paired with a custom subnet (10.0.0.0/16) to isolate backend resources.

* **Compute Engine:** An e2-standard-2 virtual machine that utilizes a startup script to automatically install Node.js, clone the Gallery application repository, inject dynamic environment variables, and configure systemd for automatic restart on boot.

* **Cloud SQL Database:** A secure, 2nd-gen MySQL instance (db-n1-standard-1) configured exclusively with a Private IP to completely prevent unauthorized public internet exposure.

* **Cloud Storage Bucket:** A publicly readable GCP storage bucket used to seamlessly store and retrieve user-uploaded images.

* **Security & IAM:** A dedicated Service Account enforcing least-privilege access (roles/cloudsql.client and roles/storage.objectAdmin), alongside strict firewall rules allowing only HTTP, HTTPS, and SSH traffic.

* **Remote State Management:** Terraform state files are securely managed and versioned using a Google Cloud Storage (GCS) backend.

## Architecture Diagram

```
[Public Internet]
│
▼
[Firewall Rules] (Allows TCP 22, 80, 443)
│
▼
[Compute Engine VM] (Node.js App Server)
│
├─── API / Uploads ───► [Cloud Storage Bucket] (Public Viewer Access)
│
└─── Private VPC Peering ───► [Cloud SQL MySQL] (Private IP Only)
```

## File Structure & Configuration
* **main.tf:** Contains the core infrastructure resources including the VPC, Subnet, VM, Cloud SQL instance, Storage Bucket, IAM bindings, and the automated Bash startup script.

* **variables.tf:** Parameterized variables for the project ID, region, and zones to ensure codebase modularity.

* **outputs.tf:** Dynamically outputs the application's public URL and the database's private IP address upon successful deployment.

* **requirements.tf:** Specifies the required Terraform version, the Google provider configuration (version 4.0+), and the GCS backend initialization block.

## Deployment Instructions
**1. Prerequisites**

An active Google Cloud project with billing enabled.

Google Cloud CLI (gcloud) installed and authenticated via: gcloud auth application-default login

Terraform installed locally.


**2. Provisioning the Infrastructure**

Navigate to the directory containing the .tf files and run the following commands:

```
terraform init
terraform apply
```

Note: The Cloud SQL database instance will take approximately 10 minutes to fully provision.


**3. Database Initialization**

Because the application connects to a freshly built, highly secure Cloud SQL instance via a private IP, the MySQL database tables must be initialized before registering the first user:

SSH into the deployed VM: gcloud compute ssh gallery-app-server --zone=us-central1-b

Connect to the database using the private IP outputted by Terraform: mysql -h [DATABASE_PRIVATE_IP] -u root -p

Execute the CREATE TABLE SQL statements for the users and photos schemas.

Type exit to close the database connection.


**4. Accessing the Application**

Once the terraform apply command finishes, it will print an application_public_url to the console. Click this IP address link to access the live Gallery application, register an account, and upload photos to the cloud.


**5. Infrastructure Teardown**

To avoid incurring unnecessary cloud costs, completely destroy all managed infrastructure by running:

```
terraform destroy
```

Type 'yes' when prompted to safely dismantle the VPC, VM, Database, and Storage Bucket.
