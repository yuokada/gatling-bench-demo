#!/usr/bin/env bash
set -euo pipefail

: "${ECS_CLUSTER:?Set ECS_CLUSTER to the ECS cluster name or ARN}"
: "${ECS_SUBNET:?Set ECS_SUBNET to a subnet ID}"
: "${ECS_SECURITY_GROUP:?Set ECS_SECURITY_GROUP to a security group ID}"
: "${ECS_EXECUTION_ROLE_ARN:?Set ECS_EXECUTION_ROLE_ARN to the task execution role ARN}"

region=${AWS_REGION:-${AWS_DEFAULT_REGION:-}}
: "${region:?Set AWS_REGION or AWS_DEFAULT_REGION}"
assign_public_ip=${ECS_ASSIGN_PUBLIC_IP:-DISABLED}
case "$assign_public_ip" in
  ENABLED|DISABLED) ;;
  *) echo 'ECS_ASSIGN_PUBLIC_IP must be ENABLED or DISABLED.' >&2; exit 1 ;;
esac

script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
template=${ECS_TASK_DEFINITION:-"$script_dir/task-definition.json"}
export AWS_PAGER=""

task_definition=$(jq -e \
  --arg role "$ECS_EXECUTION_ROLE_ARN" \
  --arg region "$region" \
  --arg log_group "${ECS_LOG_GROUP:-}" \
  --arg image "${ECS_IMAGE:-}" \
  '.executionRoleArn = $role
   | (.containerDefinitions[] | select(.name == "gatling")) |= (
       .image = (if $image == "" then .image else $image end)
       | .logConfiguration.options["awslogs-region"] = $region
       | .logConfiguration.options["awslogs-group"] =
           (if $log_group == "" then .logConfiguration.options["awslogs-group"] else $log_group end)
     )
   | select(any(.containerDefinitions[]; .name == "gatling"))' "$template")

task_definition_arn=$(aws --region "$region" ecs register-task-definition \
  --cli-input-json "$task_definition" \
  --query 'taskDefinition.taskDefinitionArn' --output text)

run_result=$(aws --region "$region" ecs run-task \
  --cluster "$ECS_CLUSTER" --launch-type FARGATE \
  --task-definition "$task_definition_arn" \
  --network-configuration "awsvpcConfiguration={subnets=[$ECS_SUBNET],securityGroups=[$ECS_SECURITY_GROUP],assignPublicIp=$assign_public_ip}")
task_arn=$(jq -er '
  if (.failures | length) > 0 then error(.failures | tostring)
  else .tasks[0].taskArn // error("ECS returned no task ARN")
  end
' <<< "$run_result")
printf 'Started ECS task %s\n' "$task_arn"

while true; do
  task=$(aws --region "$region" ecs describe-tasks \
    --cluster "$ECS_CLUSTER" --tasks "$task_arn")
  status=$(jq -er '
    if (.failures | length) > 0 then error(.failures | tostring)
    else .tasks[0].lastStatus // error("ECS returned no task status")
    end
  ' <<< "$task")
  [[ $status != STOPPED ]] || break
  sleep 15
done

jq '.tasks[0] | {stoppedReason, containers: [.containers[] | {name, exitCode, reason}]}' <<< "$task"
exit_code=$(jq -r '.tasks[0].containers[] | select(.name == "gatling") | .exitCode // empty' <<< "$task")
if [[ -z $exit_code ]]; then
  echo 'Gatling did not return a container exit code.' >&2
  exit 1
fi
exit "$exit_code"
