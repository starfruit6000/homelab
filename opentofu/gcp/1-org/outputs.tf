output "environment_folder_ids" {
  description = "Numeric folder IDs for application environment folders (for google_project.folder_id)."
  value = {
    for env, folder in google_folder.environments : env => folder.folder_id
  }
}

output "environment_folder_names" {
  description = "Resource names (folders/<id>) for application environment folders."
  value = {
    for env, folder in google_folder.environments : env => folder.name
  }
}
