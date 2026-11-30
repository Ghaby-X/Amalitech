# Tagging policy: CostCenter

**Rule:** every EC2 instance and EBS volume carries a `CostCenter` tag whose value
looks like `CC-<number>` (for example `CC-1042`). Without it, nobody can say
whose spend a resource is, and nobody owns cleaning it up.

## Layers

| Layer | Mechanism | Effect | In this lab |
|---|---|---|---|
| Prevent | IAM policy, explicit `Deny` | `RunInstances` without a valid `CostCenter` tag fails | Developer role, [`tag_enforcement`](../terraform/modules/governance/tag_enforcement/main.tf) |
| Prevent (org-wide) | Service Control Policy | Same, for every principal in the account, admins included | Below - needs the organization's management account |
| Detect | AWS Config `REQUIRED_TAGS` rule | Flags existing instances and volumes without the tag | [`config_rules`](../terraform/modules/governance/config_rules/main.tf) |

This account is a member of an AWS Organization and can't manage SCPs, so the
preventive layer here is the IAM policy. The SCP below is what the organization
admin would attach to the account or its OU.

## IAM policy (applied)

The developer role may launch instances, but these explicit Denies override
any Allow:

```json
{
  "Sid": "DenyLaunchWithoutCostCenter",
  "Effect": "Deny",
  "Action": "ec2:RunInstances",
  "Resource": ["arn:aws:ec2:*:*:instance/*", "arn:aws:ec2:*:*:volume/*"],
  "Condition": { "Null": { "aws:RequestTag/CostCenter": "true" } }
},
{
  "Sid": "DenyInvalidCostCenterValue",
  "Effect": "Deny",
  "Action": "ec2:RunInstances",
  "Resource": ["arn:aws:ec2:*:*:instance/*", "arn:aws:ec2:*:*:volume/*"],
  "Condition": { "StringNotLike": { "aws:RequestTag/CostCenter": "CC-*" } }
},
{
  "Sid": "DenyRemovingCostCenter",
  "Effect": "Deny",
  "Action": "ec2:DeleteTags",
  "Resource": "*",
  "Condition": { "ForAnyValue:StringEquals": { "aws:TagKeys": ["CostCenter"] } }
}
```

## SCP (for the organization admin)

The same statements as a Service Control Policy. SCPs never grant access, so
only the Denies are needed:

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "DenyLaunchWithoutCostCenter",
      "Effect": "Deny",
      "Action": "ec2:RunInstances",
      "Resource": ["arn:aws:ec2:*:*:instance/*", "arn:aws:ec2:*:*:volume/*"],
      "Condition": { "Null": { "aws:RequestTag/CostCenter": "true" } }
    },
    {
      "Sid": "DenyInvalidCostCenterValue",
      "Effect": "Deny",
      "Action": "ec2:RunInstances",
      "Resource": ["arn:aws:ec2:*:*:instance/*", "arn:aws:ec2:*:*:volume/*"],
      "Condition": { "StringNotLike": { "aws:RequestTag/CostCenter": "CC-*" } }
    },
    {
      "Sid": "DenyRemovingCostCenter",
      "Effect": "Deny",
      "Action": "ec2:DeleteTags",
      "Resource": "*",
      "Condition": { "ForAnyValue:StringEquals": { "aws:TagKeys": ["CostCenter"] } }
    }
  ]
}
```

Services that launch instances for you (Auto Scaling, EKS node groups) pass
the tags from their launch template. Put `CostCenter` there, as this lab's
Auto Scaling group does, or those launches will be denied too.

## Proof

[`scripts/tag-policy-demo.sh`](../scripts/tag-policy-demo.sh) assumes the
developer role and calls `RunInstances --dry-run`. Nothing is launched:

| Request | Result |
|---|---|
| No `CostCenter` tag | Denied, explicit deny |
| `CostCenter=marketing` | Denied, value doesn't match `CC-*` |
| `CostCenter=CC-1042` | Allowed (`DryRunOperation`) |

Output: [`reports/04-tag-policy/demo.txt`](../reports/04-tag-policy/demo.txt).

## Making the tag useful for billing

A tag only shows up in Cost Explorer and Budgets after it is activated as a
**cost allocation tag** in the Billing console. That's done in the management
(payer) account. In this member account the setting isn't available, so the
lab's budget covers the whole account.
