variable "ci_apply_enabled" {
  description = "Create the role that lets GitHub Actions apply merges to main. Read docs/runbooks/switch-on-ci.md first."
  type        = bool
  default     = false
}
