# Alert delivery: Alertmanager publishes to this SNS topic, SNS emails you.
# alert_email goes in terraform.tfvars (gitignored). Leave it empty to create the topic without a subscription.
variable "alert_email" {
  type        = string
  default     = ""
  description = "Address that receives pages. AWS sends a confirmation email you must click once."
}

resource "aws_sns_topic" "alerts" {
  name = "${var.cluster_name}-alerts"
}

resource "aws_sns_topic_subscription" "email" {
  count     = var.alert_email == "" ? 0 : 1
  topic_arn = aws_sns_topic.alerts.arn
  protocol  = "email"
  endpoint  = var.alert_email
}

# Lab shortcut: Alertmanager signs its SNS calls with the node's instance role (IMDS), so the role gets publish
# rights on this one topic only. A production setup would give Alertmanager its own role (IRSA or Pod Identity).
data "aws_iam_policy_document" "publish_alerts" {
  statement {
    actions   = ["sns:Publish"]
    resources = [aws_sns_topic.alerts.arn]
  }
}

resource "aws_iam_role_policy" "nodes_publish_alerts" {
  name   = "publish-alerts"
  role   = module.eks.eks_managed_node_groups["spot"].iam_role_name
  policy = data.aws_iam_policy_document.publish_alerts.json
}

output "alerts_topic_arn" {
  value = aws_sns_topic.alerts.arn
}
