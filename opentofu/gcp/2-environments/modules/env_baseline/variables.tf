variable "env" {
  type = string
}

variable "org_name" {
  type = string
}

variable "readonly_user" {
  type = string
}

variable "admin_user" {
  type = string
}

variable "tofu_apply_org_sa" {
  type = string
}

variable "tofu_plan_sa" {
  type    = string
  default = ""
}

variable "tofu_apply_env_sa" {
  type    = string
  default = ""
}
