# Incident timeline

| Time (UTC) | Event |
|---|---|
| 20:21:50 | chaos.sh cpu injected |
| 20:26:27 | techstream-cpu-saturated: Alarm updated from OK to ALARM |
| 20:26:29 | SSM rolling restart: Success (2/2 instances) |
| 20:26:45 | Auto Scaling: Launching a new EC2 instance: i-0727dddffb8fad879 |
| 20:28:27 | techstream-cpu-saturated: Alarm updated from ALARM to OK |
| | remediation Lambda finished in 10.6 s |
