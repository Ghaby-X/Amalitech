# Golden Signals for the TechStream web tier, all in CloudWatch:
#   Latency    - ALB TargetResponseTime p50/p90/p99, with an ML anomaly band
#   Traffic    - ALB RequestCount, with an ML anomaly band
#   Errors     - target 5xx count and error rate (5xx / requests)
#   Saturation - ASG CPU, memory (CloudWatch agent), ALB active connections
#
# Alarms:
#   error-rate  > 5% for 2 min  -> EventBridge -> remediation Lambda
#                               -> CloudWatch investigation (AI root cause)
#   cpu-saturated > 80% 3 min   -> EventBridge -> remediation Lambda (scale out)
#   latency-anomaly             -> outside the learned band -> investigation
#   error-rate-escalation       -> still > 5% after 10 min -> SNS email:
#                                  a human is woken only if self-healing failed

data "aws_region" "current" {}

locals {
  region                = data.aws_region.current.region
  alb                   = var.alb_arn_suffix
  investigation_actions = var.investigation_action_arn == "" ? [] : [var.investigation_action_arn]
  # 5xx / requests, 0 when there is no traffic.
  error_rate_expression = "IF(requests > 0, 100 * FILL(errors, 0) / requests, 0)"
}

# --- Escalation (human) ---

resource "aws_sns_topic" "escalation" {
  name              = "${var.name}-escalation"
  kms_master_key_id = var.kms_key_arn
  tags              = var.tags
}

resource "aws_sns_topic_subscription" "email" {
  topic_arn = aws_sns_topic.escalation.arn
  protocol  = "email"
  endpoint  = var.alert_email
}

# --- Alarms ---

resource "aws_cloudwatch_metric_alarm" "error_rate" {
  alarm_name          = "${var.name}-error-rate"
  alarm_description   = "Error rate above ${var.error_rate_threshold_percent}% - triggers automated remediation and a CloudWatch investigation."
  comparison_operator = "GreaterThanThreshold"
  threshold           = var.error_rate_threshold_percent
  evaluation_periods  = 2
  datapoints_to_alarm = 2
  treat_missing_data  = "notBreaching"
  alarm_actions       = local.investigation_actions

  metric_query {
    id          = "error_rate"
    expression  = local.error_rate_expression
    label       = "Error rate (%)"
    return_data = true
  }

  metric_query {
    id = "errors"
    metric {
      namespace   = "AWS/ApplicationELB"
      metric_name = "HTTPCode_Target_5XX_Count"
      dimensions  = { LoadBalancer = local.alb }
      period      = 60
      stat        = "Sum"
    }
  }

  metric_query {
    id = "requests"
    metric {
      namespace   = "AWS/ApplicationELB"
      metric_name = "RequestCount"
      dimensions  = { LoadBalancer = local.alb }
      period      = 60
      stat        = "Sum"
    }
  }

  tags = var.tags
}

resource "aws_cloudwatch_metric_alarm" "error_rate_escalation" {
  alarm_name          = "${var.name}-error-rate-escalation"
  alarm_description   = "Error rate still above ${var.error_rate_threshold_percent}% after ${var.escalation_minutes} min - automated remediation did not fix it. Page an engineer."
  comparison_operator = "GreaterThanThreshold"
  threshold           = var.error_rate_threshold_percent
  evaluation_periods  = var.escalation_minutes
  datapoints_to_alarm = var.escalation_minutes
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.escalation.arn]
  ok_actions          = [aws_sns_topic.escalation.arn]

  metric_query {
    id          = "error_rate"
    expression  = local.error_rate_expression
    label       = "Error rate (%)"
    return_data = true
  }

  metric_query {
    id = "errors"
    metric {
      namespace   = "AWS/ApplicationELB"
      metric_name = "HTTPCode_Target_5XX_Count"
      dimensions  = { LoadBalancer = local.alb }
      period      = 60
      stat        = "Sum"
    }
  }

  metric_query {
    id = "requests"
    metric {
      namespace   = "AWS/ApplicationELB"
      metric_name = "RequestCount"
      dimensions  = { LoadBalancer = local.alb }
      period      = 60
      stat        = "Sum"
    }
  }

  tags = var.tags
}

resource "aws_cloudwatch_metric_alarm" "cpu_saturated" {
  alarm_name          = "${var.name}-cpu-saturated"
  alarm_description   = "Average CPU above ${var.cpu_threshold_percent}% - triggers automated remediation (restart and scale out)."
  namespace           = "AWS/EC2"
  metric_name         = "CPUUtilization"
  dimensions          = { AutoScalingGroupName = var.asg_name }
  statistic           = "Average"
  period              = 60
  evaluation_periods  = 3
  datapoints_to_alarm = 3
  comparison_operator = "GreaterThanThreshold"
  threshold           = var.cpu_threshold_percent
  treat_missing_data  = "notBreaching"
  alarm_actions       = local.investigation_actions

  tags = var.tags
}

# ML anomaly detection: CloudWatch learns the normal range of p90 latency
# (time of day, trend) and alarms when it leaves the band.
resource "aws_cloudwatch_metric_alarm" "latency_anomaly" {
  alarm_name          = "${var.name}-latency-anomaly"
  alarm_description   = "p90 latency outside the band CloudWatch anomaly detection learned for it."
  comparison_operator = "GreaterThanUpperThreshold"
  evaluation_periods  = 3
  datapoints_to_alarm = 3
  threshold_metric_id = "band"
  treat_missing_data  = "notBreaching"
  alarm_actions       = local.investigation_actions

  metric_query {
    id          = "band"
    expression  = "ANOMALY_DETECTION_BAND(latency, 3)"
    label       = "Expected p90 latency"
    return_data = true
  }

  metric_query {
    id          = "latency"
    return_data = true
    metric {
      namespace   = "AWS/ApplicationELB"
      metric_name = "TargetResponseTime"
      dimensions  = { LoadBalancer = local.alb }
      period      = 60
      stat        = "p90"
    }
  }

  tags = var.tags
}

# Traffic anomaly model, used by the dashboard band.
resource "aws_cloudwatch_metric_alarm" "traffic_anomaly" {
  alarm_name          = "${var.name}-traffic-anomaly"
  alarm_description   = "Request count outside its learned band (drop or surge)."
  comparison_operator = "LessThanLowerOrGreaterThanUpperThreshold"
  evaluation_periods  = 5
  datapoints_to_alarm = 5
  threshold_metric_id = "band"
  treat_missing_data  = "notBreaching"

  metric_query {
    id          = "band"
    expression  = "ANOMALY_DETECTION_BAND(traffic, 3)"
    label       = "Expected requests"
    return_data = true
  }

  metric_query {
    id          = "traffic"
    return_data = true
    metric {
      namespace   = "AWS/ApplicationELB"
      metric_name = "RequestCount"
      dimensions  = { LoadBalancer = local.alb }
      period      = 60
      stat        = "Sum"
    }
  }

  tags = var.tags
}

# --- Dashboard ---

resource "aws_cloudwatch_dashboard" "golden_signals" {
  dashboard_name = "${var.name}-golden-signals"
  dashboard_body = jsonencode({
    start          = "-PT3H"
    periodOverride = "inherit"
    widgets = [
      {
        type = "alarm", x = 0, y = 0, width = 24, height = 3
        properties = {
          title = "Alarms"
          alarms = [
            aws_cloudwatch_metric_alarm.error_rate.arn,
            aws_cloudwatch_metric_alarm.cpu_saturated.arn,
            aws_cloudwatch_metric_alarm.latency_anomaly.arn,
            aws_cloudwatch_metric_alarm.error_rate_escalation.arn,
          ]
        }
      },
      {
        type = "metric", x = 0, y = 3, width = 12, height = 7
        properties = {
          title  = "Latency - target response time (s)"
          region = local.region
          view   = "timeSeries"
          period = 60
          metrics = [
            [{ expression = "ANOMALY_DETECTION_BAND(p90, 3)", id = "band", label = "p90 expected (ML band)", color = "#95a5a6" }],
            ["AWS/ApplicationELB", "TargetResponseTime", "LoadBalancer", local.alb, { stat = "p50", label = "p50" }],
            ["AWS/ApplicationELB", "TargetResponseTime", "LoadBalancer", local.alb, { stat = "p90", id = "p90", label = "p90" }],
            ["AWS/ApplicationELB", "TargetResponseTime", "LoadBalancer", local.alb, { stat = "p99", label = "p99" }],
          ]
        }
      },
      {
        type = "metric", x = 12, y = 3, width = 12, height = 7
        properties = {
          title  = "Traffic - requests per minute"
          region = local.region
          view   = "timeSeries"
          period = 60
          metrics = [
            [{ expression = "ANOMALY_DETECTION_BAND(req, 3)", id = "band", label = "expected (ML band)", color = "#95a5a6" }],
            ["AWS/ApplicationELB", "RequestCount", "LoadBalancer", local.alb, { stat = "Sum", id = "req", label = "requests" }],
          ]
        }
      },
      {
        type = "metric", x = 0, y = 10, width = 12, height = 7
        properties = {
          title  = "Errors - 5xx and error rate"
          region = local.region
          view   = "timeSeries"
          period = 60
          metrics = [
            [{ expression = local.error_rate_expression, id = "rate", label = "error rate (%)", yAxis = "right", color = "#d62728" }],
            ["AWS/ApplicationELB", "HTTPCode_Target_5XX_Count", "LoadBalancer", local.alb, { stat = "Sum", id = "errors", label = "5xx count" }],
            ["AWS/ApplicationELB", "RequestCount", "LoadBalancer", local.alb, { stat = "Sum", id = "requests", visible = false }],
          ]
          annotations = { horizontal = [{ value = var.error_rate_threshold_percent, label = "alarm: ${var.error_rate_threshold_percent}%", yAxis = "right", color = "#d62728" }] }
          yAxis       = { right = { min = 0, max = 100, label = "%" } }
        }
      },
      {
        type = "metric", x = 12, y = 10, width = 12, height = 7
        properties = {
          title  = "Saturation - CPU, memory, connections"
          region = local.region
          view   = "timeSeries"
          period = 60
          metrics = [
            ["AWS/EC2", "CPUUtilization", "AutoScalingGroupName", var.asg_name, { stat = "Average", label = "CPU % (avg)" }],
            ["TechStream", "mem_used_percent", "AutoScalingGroupName", var.asg_name, { stat = "Average", label = "memory % (avg)" }],
            ["AWS/ApplicationELB", "ActiveConnectionCount", "LoadBalancer", local.alb, { stat = "Sum", label = "active connections", yAxis = "right" }],
            ["AWS/AutoScaling", "GroupInServiceInstances", "AutoScalingGroupName", var.asg_name, { stat = "Average", label = "instances in service", yAxis = "right" }],
          ]
          annotations = { horizontal = [{ value = var.cpu_threshold_percent, label = "CPU alarm: ${var.cpu_threshold_percent}%", color = "#ff7f0e" }] }
          yAxis       = { left = { min = 0, max = 100, label = "%" } }
        }
      },
      {
        type = "log", x = 0, y = 17, width = 12, height = 7
        properties = {
          title  = "Automated remediation log"
          region = local.region
          view   = "table"
          query  = "SOURCE '${var.remediation_log_group}' | fields @timestamp, @message | filter @message like /REMEDIATION/ | sort @timestamp desc | limit 20"
        }
      },
      {
        type = "log", x = 12, y = 17, width = 12, height = 7
        properties = {
          title  = "5xx per instance (access log)"
          region = local.region
          view   = "bar"
          query  = "SOURCE '${var.access_log_group}' | filter status >= 500 | stats count(*) as errors by host"
        }
      },
    ]
  })
}
