#!/bin/bash
set -e

simulation_class=${SIMULATION_CLASS:-io.github.yuokada.simulations.BasicSimulation}

if [[ -z ${S3_BUCKET:-} ]]; then
  exec ./mvnw gatling:test "-Dgatling.simulationClass=$simulation_class"
fi

shopt -s nullglob
existing_reports=(target/gatling/*/index.html)
simulation_status=0
./mvnw gatling:test "-Dgatling.simulationClass=$simulation_class" || simulation_status=$?

reports=()
for report in target/gatling/*/index.html; do
  for existing_report in "${existing_reports[@]}"; do
    if [[ $report == "$existing_report" ]]; then
      continue 2
    fi
  done
  reports+=("$report")
done

if ((${#reports[@]} != 1)); then
  printf 'Expected one new Gatling HTML report, found %s.\n' "${#reports[@]}" >&2
  if ((simulation_status == 0)); then
    exit 1
  fi
  exit "$simulation_status"
fi

report_dir=${reports[0]%/index.html}
upload_status=0
aws s3 cp --recursive "$report_dir" "s3://$S3_BUCKET/gatling-results/${report_dir##*/}/" || upload_status=$?
if ((simulation_status != 0)); then
  exit "$simulation_status"
fi
exit "$upload_status"
