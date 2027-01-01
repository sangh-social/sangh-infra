variable "env" {
  description = "staging or production. It names every resource and becomes APP_ENV."
  type        = string

  validation {
    condition     = contains(["staging", "production"], var.env)
    error_message = "The backend knows only staging and production."
  }
}

variable "domain" {
  description = "The domain given to AWS in global/."
  type        = string
}

variable "api_subdomain" {
  description = "The API's name under the domain: api.staging, or api for production."
  type        = string
}

variable "mail_from_name" {
  description = "Sender name people see on our emails."
  type        = string
}

variable "log_level" {
  description = "Lowest level the program writes: debug, info, warn or error."
  type        = string
}

variable "log_retention_days" {
  description = "How long CloudWatch keeps the logs."
  type        = number
}

variable "deploy_subject" {
  description = "The one GitHub branch that may deploy, as written in the token GitHub gives its workflows."
  type        = string
}

variable "api_reserved_concurrency" {
  description = "Most copies of the API at once: the cap on what a flood of requests can cost. -1 means no cap."
  type        = number
}

variable "google_client_ids" {
  description = "OAuth client ids whose Google sign-ins are accepted. Not secrets: every app carries its own. Empty turns Google sign-in off."
  type        = list(string)
  default     = []
}

variable "schedules_enabled" {
  description = "Run the warm-up and the daily sweep. Off until the real image is deployed, because the placeholder cannot answer them."
  type        = bool
  default     = true
}
