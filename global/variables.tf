variable "domain" {
  description = "The domain given to AWS, such as sangh.example.com. A subdomain of a domain managed elsewhere is fine."
  type        = string

  validation {
    condition     = can(regex("^([a-z0-9]([a-z0-9-]*[a-z0-9])?\\.)+[a-z]{2,}$", var.domain))
    error_message = "Write the domain in lower case without https:// or a dot at the end, such as sangh.example.com."
  }
}

variable "alert_email" {
  description = "Where alarms and budget warnings go."
  type        = string

  validation {
    condition     = can(regex("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$", var.alert_email))
    error_message = "This is not an email address."
  }
}

variable "monthly_budget_usd" {
  description = "AWS spend a month, in US dollars, that the budget warns about."
  type        = number
  # The project's 1,000 rupees a month, less Apple (725) and the domain (80), leaves
  # about 195 rupees: a little over 2 dollars.
  default = 2
}
