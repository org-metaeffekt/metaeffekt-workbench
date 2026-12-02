#!/bin/bash

# Copyright 2009-2026 the original author or authors.
#
# Licensed under the Apache License, Version 2.0 (the "License");
# you may not use this file except in compliance with the License.
# You may obtain a copy of the License at
#
#     http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software
# distributed under the License is distributed on an "AS IS" BASIS,
# WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
# See the License for the specific language governing permissions and
# limitations under the License.

# Exit on any error
set -euo pipefail
readonly SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source_preload() {
    if [ -f "$SELF_DIR/../preload.sh" ];then
      source "$SELF_DIR/../preload.sh"
      echo "Successfully sourced preload.sh file."
    else
      echo "Terminating: preload.sh script not found."
      exit 1
    fi

    if [ -f "$SELF_DIR/../shared.sh" ]; then
      source "$SELF_DIR/../shared.sh"
      echo "Successfully sourced shared.sh file."
    else
      echo "Terminating: shared.sh script not found."
      exit 1
    fi
}

set_global_variables() {
  readonly WORKBENCH_DIR="$(realpath "$SELF_DIR/../../..")"
  readonly WORKSPACE_DIR="$WORKBENCH_DIR/tests/resources/workspace-003/inventory-index"
  readonly PROCESSORS_DIR="$WORKBENCH_DIR/processors"
  readonly KONTINUUM_PROCESSORS_DIR="$EXTERNAL_KONTINUUM_DIR/processors"

  readonly INVENTORY_INDEX_ID=inventory-index
  readonly INVENTORY_INDEX_NAME=Inventory Index
  readonly INVENTORY_INDEX_VERSION=HEAD-SNAPSHOT

  LOG_DIR="$WORKBENCH_DIR/.logs"
  logger_init "$LOG_DIR/$INVENTORY_INDEX_ID-pipeline_en.log"

  ENV_TMD_USERKEYS_FILE="$WORKBENCH_DIR/config/kosmos/kosmos.consumer.keys"

  ENV_REFERENCE_INVENTORY_DIR="$WORKBENCH_DIR/inventories/example-reference-inventory/inventory"

  ENV_REPORT_TEMPLATE_DIR="$WORKBENCH_DIR/templates/report-template"
  PARAM_SECURITY_POLICY_FILE="$WORKBENCH_DIR/policies/security-policy/security-policy.json"

  KEYSTORE_CONFIG_FILE="$WORKBENCH_DIR/config/portfolio/pm-client-TEST-keystore.p12"
  TRUSTSTORE_CONFIG_FILE="$WORKBENCH_DIR/config/portfolio/pm-client-TEST-truststore.p12"

  ENV_DESCRIPTOR_DIR="$WORKBENCH_DIR/descriptors"
  ENV_SDA_DESCRIPTOR_FILE="$ENV_DESCRIPTOR_DIR/asset-descriptor_GENERIC-software-distribution-annex.yaml"
  ENV_ILD_DESCRIPTOR_FILE="$ENV_DESCRIPTOR_DIR/asset-descriptor_GENERIC-initial-license-documentation.yaml"
  ENV_LD_DESCRIPTOR_FILE="$ENV_DESCRIPTOR_DIR/asset-descriptor_GENERIC-license-documentation.yaml"
  ENV_CAD_DESCRIPTOR_FILE="$ENV_DESCRIPTOR_DIR/asset-descriptor_GENERIC-custom-annex.yaml"
  ENV_VR_DESCRIPTOR_FILE="$ENV_DESCRIPTOR_DIR/asset-descriptor_GENERIC-vulnerability-report.yaml"
  ENV_CR_DESCRIPTOR_FILE="$ENV_DESCRIPTOR_DIR/asset-descriptor_GENERIC-cert-report.yaml"
  ENV_VSR_DESCRIPTOR_FILE="$ENV_DESCRIPTOR_DIR/asset-descriptor_GENERIC-vulnerability-summary-report.yaml"
  ENV_LANGUAGE="en"

  TENANT_ID="metaeffekt"
  PROJECT_ID=$INVENTORY_INDEX_ID
}

prepare_workspace() {
  echo Prepare
  # THESE should be created implicitly; trying to life without
  #  create_workspace_variables "$WORKSPACE_DIR/$INVENTORY_INDEX_ID" "setup"
  #  create_workspace_variables "$WORKSPACE_DIR/$INVENTORY_INDEX_ID" "ae-inventory-importer"
  #  create_workspace_variables "$WORKSPACE_DIR/$INVENTORY_INDEX_ID" "ae-inventory-query-service"
}

update_mirror() {
  MIRROR_TARGET_DIR="$EXTERNAL_VULNERABILITY_MIRROR_DIR"
  MIRROR_ARCHIVE_URL="$EXTERNAL_VULNERABILITY_MIRROR_URL"

  CMD=(mvn -f "$KONTINUUM_PROCESSORS_DIR/mirror/mirror_download-index.xml" compile)
  [ -n "${AE_CORE_VERSION:-}" ] && CMD+=("-Dae.core.version=$AE_CORE_VERSION")
  [ -n "${AE_ARTIFACT_ANALYSIS_VERSION:-}" ] && CMD+=("-Dae.artifact.analysis.version=$AE_ARTIFACT_ANALYSIS_VERSION")

  CMD+=("-Dparam.mirror.archive.url=$MIRROR_ARCHIVE_URL")
  CMD+=("-Denv.vulnerability.mirror.dir=$MIRROR_TARGET_DIR")

  pass_command_info_to_logger "update_mirror"
}

# $1: input dir
# $2: scan dir
# $3: output inventory
extractInventoryFromAsset() {
  CMD=(mvn -f "$KONTINUUM_PROCESSORS_DIR/prepare/prepare_scan-directory.xml" process-resources)
  [ "${DEBUG:-}" = "true" ] && CMD+=("-X")
  [ -n "${AE_CORE_VERSION:-}" ] && CMD+=("-Dae.core.version=$AE_CORE_VERSION")
  [ -n "${AE_ARTIFACT_ANALYSIS_VERSION:-}" ] && CMD+=("-Dae.artifact.analysis.version=$AE_ARTIFACT_ANALYSIS_VERSION")
  [ -n "${LOCAL_MAVEN_REPO:-}" ] && CMD+=("-Dmaven.repo.local=$LOCAL_MAVEN_REPO")
  CMD+=("-Dparam.reference.inventory.dir=$ENV_REFERENCE_INVENTORY_DIR")
  CMD+=("-Dinput.extract.dir=$1")
  CMD+=("-Doutput.scan.dir=$2")
  CMD+=("-Doutput.inventory.file=$3")
  CMD+=("-X")

  pass_command_info_to_logger "extract"
}

# $1: input inventory dir
# $2: output inventory dir
# $3: transform script
prepareInventories() {
  CMD=(mvn -f "$KONTINUUM_PROCESSORS_DIR/util/util_transform-inventories.xml" process-resources)
  [ -n "${AE_CORE_VERSION:-}" ] && CMD+=("-Dae.core.version=$AE_CORE_VERSION")
  [ -n "${AE_ARTIFACT_ANALYSIS_VERSION:-}" ] && CMD+=("-Dae.artifact.analysis.version=$AE_ARTIFACT_ANALYSIS_VERSION")
  CMD+=("-Dinput.inventory.dir=$1")
  CMD+=("-Doutput.inventory.dir=$2")
  CMD+=("-Dparam.kotlin.script.file=$3")

  pass_command_info_to_logger "prepare"
}

# $1: input file
# $2: project name
# $3: asset group id
# $4: asset name
# $5: asset version
portfolioUpload() {
  CMD=(mvn -f "$KONTINUUM_PROCESSORS_DIR/prepare/prepare_portfolio-upload.xml" process-resources)
  [ "${DEBUG:-}" = "true" ] && CMD+=("-X")
  [ -n "${AE_CORE_VERSION:-}" ] && CMD+=("-Dae.core.version=$AE_CORE_VERSION")
  [ -n "${AE_ARTIFACT_ANALYSIS_VERSION:-}" ] && CMD+=("-Dae.artifact.analysis.version=$AE_ARTIFACT_ANALYSIS_VERSION")
  [ -n "${AE_PORTFOLIO_MANAGER_VERSION:-}" ] && CMD+=("-Dae.portfolio.manager.version=$AE_PORTFOLIO_MANAGER_VERSION")
  [ -n "${LOCAL_MAVEN_REPO:-}" ] && CMD+=("-Dmaven.repo.local=$LOCAL_MAVEN_REPO")
  CMD+=("-Dinput.file=$1")
  CMD+=("-Dparam.project.name=$2")
  CMD+=("-Dparam.asset.group.id=$3")
  CMD+=("-Dparam.asset.name=$4")
  CMD+=("-Dparam.asset.version=$5")
  CMD+=("-Dparam.portfolio.manager.url=$PORTFOLIO_MANAGER_URL")
  CMD+=("-Dparam.portfolio.manager.token=$PORTFOLIO_MANAGER_TOKEN")
  CMD+=("-Dparam.keystore.config.file=$KEYSTORE_CONFIG_FILE")
  CMD+=("-Dparam.truststore.config.file=$TRUSTSTORE_CONFIG_FILE")
  CMD+=("-Dparam.keystore.password=$PORTFOLIO_MANAGER_CLIENT_KEYSTORE_PASSWORD")
  CMD+=("-Dparam.truststore.password=$PORTFOLIO_MANAGER_CLIENT_TRUSTSTORE_PASSWORD")

  pass_command_info_to_logger "portfolio_upload"
}

# $1: output inventory dir
# $2: project name
# $3: asset group id
# $4: asset id
# $5: inventory modifier
portfolioDownload() {
  CMD=(mvn -f "$KONTINUUM_PROCESSORS_DIR/aggregate/aggregate_portfolio-download.xml" process-resources)
  [ "${DEBUG:-}" = "true" ] && CMD+=("-X")
  [ -n "${AE_CORE_VERSION:-}" ] && CMD+=("-Dae.core.version=$AE_CORE_VERSION")
  [ -n "${AE_ARTIFACT_ANALYSIS_VERSION:-}" ] && CMD+=("-Dae.artifact.analysis.version=$AE_ARTIFACT_ANALYSIS_VERSION")
  [ -n "${AE_PORTFOLIO_MANAGER_VERSION:-}" ] && CMD+=("-Dae.portfolio.manager.version=$AE_PORTFOLIO_MANAGER_VERSION")
  [ -n "${LOCAL_MAVEN_REPO:-}" ] && CMD+=("-Dmaven.repo.local=$LOCAL_MAVEN_REPO")
  CMD+=("-Doutput.inventory.dir=$1")
  CMD+=("-Dparam.project.name=$2")
  CMD+=("-Dparam.asset.group.id=$3")
  CMD+=("-Dparam.asset.id=$4")
  CMD+=("-Dparam.inventory.modifier=$5")
  CMD+=("-Dparam.portfolio.manager.url=$PORTFOLIO_MANAGER_URL")
  CMD+=("-Dparam.portfolio.manager.token=$PORTFOLIO_MANAGER_TOKEN")
  CMD+=("-Dparam.keystore.config.file=$KEYSTORE_CONFIG_FILE")
  CMD+=("-Dparam.truststore.config.file=$TRUSTSTORE_CONFIG_FILE")
  CMD+=("-Dparam.keystore.password=$PORTFOLIO_MANAGER_CLIENT_KEYSTORE_PASSWORD")
  CMD+=("-Dparam.truststore.password=$PORTFOLIO_MANAGER_CLIENT_TRUSTSTORE_PASSWORD")

  pass_command_info_to_logger "portfolio_download"

  find $WORKSPACE_DIR/03_aggregated/portfolio -type f -name "*.zip" -print0 | while IFS= read -r -d '' zip_file; do
      zip_dir=$(dirname "$zip_file")
      unzip -q -j "$zip_file" "*_report.xlsx" "*_report.xls" -d "$zip_dir" || true
      extracted_file=$(find "$zip_dir" -maxdepth 1 -type f \( -name "*_report.xlsx" -o -name "*_report.xls" \) | head -n 1)
      if [ -n "$extracted_file" ]; then
          mv "$extracted_file" "$WORKSPACE_DIR/03_aggregated/portfolio/inventory-index-portfolio-reference.xlsx"
          rm $zip_file
      fi
  done
}

# $1: input inventory file
# $2: output inventory file
# $3: tmp dir
# $4: asset id (may include major version)
# $5: assessment context (default)
# $6: title
# $7: subtitle
# $8: footer
enrichInventory() {
  ASSESSMENT_DIR="$WORKBENCH_DIR/assessments/$TENANT_ID/$PROJECT_ID/$4/$5/assessments"
  CONTEXT_DIR="$WORKBENCH_DIR/assessments/$TENANT_ID/$PROJECT_ID/$4/$5/context"
  CORRELATION_DIR="$WORKBENCH_DIR/correlations/shared"
  SECURITY_POLICY_ACTIVE_IDS="assessment_enrichment_configuration"
  ACTIVATE_MSRC="false"
  ACTIVATE_EUVD="true"

  CMD=(mvn -f "$KONTINUUM_PROCESSORS_DIR/advise/advise_enrich-inventory.xml" process-resources)
  [ -n "${AE_CORE_VERSION:-}" ] && CMD+=("-Dae.core.version=$AE_CORE_VERSION")
  [ -n "${AE_ARTIFACT_ANALYSIS_VERSION:-}" ] && CMD+=("-Dae.artifact.analysis.version=$AE_ARTIFACT_ANALYSIS_VERSION")
  CMD+=("-Dinput.inventory.file=$1")

  CMD+=("-Doutput.inventory.file=$2")
  CMD+=("-Doutput.tmp.dir=$3")

  CMD+=("-Dparam.security.policy.file=$PARAM_SECURITY_POLICY_FILE")
  CMD+=("-Dparam.security.policy.active.ids=$SECURITY_POLICY_ACTIVE_IDS")
  CMD+=("-Dparam.assessment.dirs=$ASSESSMENT_DIR")
  CMD+=("-Dparam.correlation.dir=$CORRELATION_DIR")
  CMD+=("-Dparam.context.dirs=$CONTEXT_DIR")
  CMD+=("-Dparam.activate.msrc=$ACTIVATE_MSRC")
  CMD+=("-Dparam.activate.euvd=$ACTIVATE_EUVD")

  CMD+=("-Dparam.dashboard.title=$6")
  CMD+=("-Dparam.dashboard.subtitle=$7")
  CMD+=("-Dparam.dashboard.footer=$8")

  # enable threat catalog
  CMD+=("-Dparam.activate.threat=true")
  CMD+=("-Dparam.threat.catalog.file=$WORKBENCH_DIR/config/threat-catalog/default-catalog.yaml")

  CMD+=("-Denv.vulnerability.mirror.dir=$EXTERNAL_VULNERABILITY_MIRROR_DIR/.database")

  pass_command_info_to_logger "enrich_inventory"
}

# $1: input inventory file
# $2: output dashboard file
# $3: asset id
# $4: assessment context
createVulnerabilityAssessmentDashboard() {
  SECURITY_POLICY_ACTIVE_IDS="assessment_enrichment_configuration"

  CMD=(mvn -f "$KONTINUUM_PROCESSORS_DIR/advise/advise_create-dashboard.xml" process-resources)
  [ -n "${AE_CORE_VERSION:-}" ] && CMD+=("-Dae.core.version=$AE_CORE_VERSION")
  [ -n "${AE_ARTIFACT_ANALYSIS_VERSION:-}" ] && CMD+=("-Dae.artifact.analysis.version=$AE_ARTIFACT_ANALYSIS_VERSION")
  CMD+=("-Dinput.inventory.file=$1")

  CMD+=("-Doutput.dashboard.file=$2")

  CMD+=("-Dparam.security.policy.file=$PARAM_SECURITY_POLICY_FILE")
  CMD+=("-Dparam.security.policy.active.ids=$SECURITY_POLICY_ACTIVE_IDS")
  CMD+=("-Dparam.tenant.id=$TENANT_ID")
  CMD+=("-Dparam.asset.id=$3")
  CMD+=("-Dparam.assessment.context=$4")

  # enable threat data, threat prioritization and exploitability label
  CMD+=("-Dparam.feature.threats=true")
  CMD+=("-Dparam.feature.exploitability=true")

  CMD+=("-Denv.vulnerability.mirror.dir=$EXTERNAL_VULNERABILITY_MIRROR_DIR/.database")
  CMD+=("-Denv.vulnerability.assessment.api=A")
  CMD+=("-X")

  pass_command_info_to_logger "create_vulnerability_assessment_dashboard"
}

# $1: input inventory
# $2: asset id
# $3: asset name
# $4: asset version
# $5: asset path
# $6: asset type
attachAssetMetadata() {
  CMD=(mvn -f "$KONTINUUM_PROCESSORS_DIR/advise/advise_attach-metadata.xml" process-resources)
  [ "${DEBUG:-}" = "true" ] && CMD+=("-X")
  [ -n "${AE_CORE_VERSION:-}" ] && CMD+=("-Dae.core.version=$AE_CORE_VERSION")
  [ -n "${AE_ARTIFACT_ANALYSIS_VERSION:-}" ] && CMD+=("-Dae.artifact.analysis.version=$AE_ARTIFACT_ANALYSIS_VERSION")
  [ -n "${LOCAL_MAVEN_REPO:-}" ] && CMD+=("-Dmaven.repo.local=$LOCAL_MAVEN_REPO")
  CMD+=("-Dinput.inventory.file=$1")
  CMD+=("-Doutput.inventory.file=$1")
  CMD+=("-Dparam.metadata.asset.id=$2")
  CMD+=("-Dparam.metadata.asset.name=$3")
  CMD+=("-Dparam.metadata.asset.version=$4")
  CMD+=("-Dparam.metadata.asset.path=$5")
  CMD+=("-Dparam.metadata.asset.type=$6")

  pass_command_info_to_logger "attach-metadata"
}


# $1: inventory dir
# $2: inventory path ???
# $3: advisor dirs
# $4: dashboard dirs
# $5: reports dir
# $6: output html file
createOverview() {
  CMD=(mvn -f "$KONTINUUM_PROCESSORS_DIR/portfolio/portfolio_create-overview.xml" process-resources -X)
  [ "${DEBUG:-}" = "true" ] && CMD+=("-X")
  [ -n "${AE_CORE_VERSION:-}" ] && CMD+=("-Dae.core.version=$AE_CORE_VERSION")
  [ -n "${AE_ARTIFACT_ANALYSIS_VERSION:-}" ] && CMD+=("-Dae.artifact.analysis.version=$AE_ARTIFACT_ANALYSIS_VERSION")
  [ -n "${LOCAL_MAVEN_REPO:-}" ] && CMD+=("-Dmaven.repo.local=$LOCAL_MAVEN_REPO")
  CMD+=("-Dinput.inventory.dir=$1")
  CMD+=("-Dinput.inventory.path=$2")
  CMD+=("-Dinput.advisor.inventories.dir=$3")
  CMD+=("-Dinput.dashboards.dir=$4")
  CMD+=("-Dinput.reports.dir=$5")
  CMD+=("-Doutput.overview.file=$6")
  CMD+=("-Dparam.security.policy.file=$PARAM_SECURITY_POLICY_FILE")

  pass_command_info_to_logger "create_overview"
}

enrichInventoryWithReference() {

  CMD=(mvn -f "$KONTINUUM_PROCESSORS_DIR/util/util_enrich-with-reference.xml" process-resources)
  [ -n "${AE_CORE_VERSION:-}" ] && CMD+=("-Dae.core.version=$AE_CORE_VERSION")
  [ -n "${AE_ARTIFACT_ANALYSIS_VERSION:-}" ] && CMD+=("-Dae.artifact.analysis.version=$AE_ARTIFACT_ANALYSIS_VERSION")
  CMD+=("-Dinput.inventory.file=$1")
  CMD+=("-Doutput.inventory.file=$2")
  CMD+=("-Dparam.reference.inventory.dir=$3")

  pass_command_info_to_logger "enrich-with-reference"
}

applyBusinessCase() {
  CMD=(mvn -f "$KONTINUUM_PROCESSORS_DIR/util/util_apply-business-case.xml" process-resources)
  [ -n "${AE_CORE_VERSION:-}" ] && CMD+=("-Dae.core.version=$AE_CORE_VERSION")
  [ -n "${AE_ARTIFACT_ANALYSIS_VERSION:-}" ] && CMD+=("-Dae.artifact.analysis.version=$AE_ARTIFACT_ANALYSIS_VERSION")
  CMD+=("-Dinput.inventory.file=$1")
  CMD+=("-Doutput.inventory.file=$2")
  CMD+=("-Dparam.language.mode=en_US")
  CMD+=("-Dparam.source.mode=DISTRIBUTION_ANNEX")
  CMD+=("-Dparam.notice.mode.overwrite=true")
  CMD+=("-Dparam.reference.inventory.dir=$3")

  CMD+=("-Denv.tmd.source=$TMD_SOURCE")
  CMD+=("-Denv.tmd.userkeys.file=$ENV_TMD_USERKEYS_FILE")
  CMD+=("-Denv.tmd.password=$TMD_PASSWORD")

  pass_command_info_to_logger "apply-business-case"
}

# $1: input inventory file
# $1: target licenses dir
# $2: target components dir
aggregateLicenses() {
  CMD=(mvn -f "$KONTINUUM_PROCESSORS_DIR/util/util_aggregate-licenses.xml" process-resources)
  [ -n "${AE_CORE_VERSION:-}" ] && CMD+=("-Dae.core.version=$AE_CORE_VERSION")
  [ -n "${AE_ARTIFACT_ANALYSIS_VERSION:-}" ] && CMD+=("-Dae.artifact.analysis.version=$AE_ARTIFACT_ANALYSIS_VERSION")
  CMD+=("-Dinput.inventory.file=$1")

  CMD+=("-Dparam.target.licenses.dir=$2")
  CMD+=("-Dparam.target.components.dir=$3")

  CMD+=("-Dparam.fail.on.missing.license.file=false")
  CMD+=("-Dparam.fail.on.missing.component.file=false")

  CMD+=("-Denv.tmd.source=$TMD_SOURCE")
  CMD+=("-Denv.tmd.userkeys.file=$ENV_TMD_USERKEYS_FILE")
  CMD+=("-Denv.tmd.password=$TMD_PASSWORD")

  pass_command_info_to_logger "aggregate-licenses"
}


# $1: input inventory dir
# $2: output pdf file
# $3: type (SDA)
# $4: descriptor file
# $5: language (en)
# $6: reference inventory dir
# $7: asset id
# $8: asset name
# $9: asset version
# $10: product name
# $11: product version
# $12: watermark
createSoftwareDistributionAnnex() {
  PARAM_OVERVIEW_ADVISORS="CERT_FR"

  CMD=(mvn -f "$KONTINUUM_PROCESSORS_DIR/report/report_create-document.xml" verify)
  [ -n "${AE_CORE_VERSION:-}" ] && CMD+=("-Dae.core.version=$AE_CORE_VERSION")
  [ -n "${AE_ARTIFACT_ANALYSIS_VERSION:-}" ] && CMD+=("-Dae.artifact.analysis.version=$AE_ARTIFACT_ANALYSIS_VERSION")

  CMD+=("-Dinput.inventory.dir=$1")
  CMD+=("-Doutput.document.file=$2")

  CMD+=("-Dparam.asset.descriptor.file=$4")
  CMD+=("-Dparam.reference.inventory.dir=$6")

  CMD+=("-Dparam.asset.id=$7")
  CMD+=("-Dparam.asset.name=$8")
  CMD+=("-Dparam.asset.version=$9")

  CMD+=("-Dparam.product.name=${10}")
  CMD+=("-Dparam.product.version=${11}")
  CMD+=("-Dparam.product.watermark=${12}")

  CMD+=("-Dparam.document.type=$3")
  CMD+=("-Dparam.document.language=$5")

  CMD+=("-Dparam.overview.advisors=$PARAM_OVERVIEW_ADVISORS")
  CMD+=("-Dparam.property.selector.organization=metaeffekt")

  CMD+=("-Denv.vulnerability.mirror.dir=$EXTERNAL_VULNERABILITY_MIRROR_DIR/.database")
  CMD+=("-Denv.workbench.dir=$WORKBENCH_DIR")
  CMD+=("-Denv.kontinuum.dir=$EXTERNAL_KONTINUUM_DIR")

  CMD+=("-Dparam.computed.inventory.dir=$WORKSPACE_DIR/tmp")

  pass_command_info_to_logger "createSoftwareDistributionAnnex"
}

main() {
  source_preload
  set_global_variables

  # setup
  update_mirror

  # fetch
  rm -rf $WORKSPACE_DIR/00_fetched/ae-inventory-index-setup
  mkdir -p $WORKSPACE_DIR/00_fetched/ae-inventory-index-setup
  curl -O -J --output-dir $WORKSPACE_DIR/00_fetched/ae-inventory-index-setup http://ae-scanner/repository/org/metaeffekt/inventory-index/inventory-index-deployment-HEAD-SNAPSHOT.zip

  rm -rf $WORKSPACE_DIR/00_fetched/ae-inventory-importer-service
  mkdir -p $WORKSPACE_DIR/00_fetched/ae-inventory-importer-service
  curl -O -J --output-dir $WORKSPACE_DIR/00_fetched/ae-inventory-importer-service http://ae-scanner/repository/org/metaeffekt/inventory-index/ae-inventory-importer-service-HEAD-SNAPSHOT-exec.jar

  rm -rf $WORKSPACE_DIR/00_fetched/ae-inventory-query-service
  mkdir -p $WORKSPACE_DIR/00_fetched/ae-inventory-query-service
  curl -O -J --output-dir $WORKSPACE_DIR/00_fetched/ae-inventory-query-service http://ae-scanner/repository/org/metaeffekt/inventory-index/ae-inventory-query-service-HEAD-SNAPSHOT-exec.jar


  # extract
  extractInventoryFromAsset $WORKSPACE_DIR/00_fetched/ae-inventory-index-setup $WORKSPACE_DIR/01_extracted/scan_setup $WORKSPACE_DIR/01_extracted/ae-inventory-index-setup-inventory-$INVENTORY_INDEX_VERSION.xlsx
  extractInventoryFromAsset $WORKSPACE_DIR/00_fetched/ae-inventory-importer-service $WORKSPACE_DIR/01_extracted/scan_ae-inventory-importer-service $WORKSPACE_DIR/01_extracted/ae-inventory-importer-service-inventory-$INVENTORY_INDEX_VERSION.xlsx
  extractInventoryFromAsset $WORKSPACE_DIR/00_fetched/ae-inventory-query-service $WORKSPACE_DIR/01_extracted/scan_ae-inventory-query-service $WORKSPACE_DIR/01_extracted/ae-inventory-query-service-inventory-$INVENTORY_INDEX_VERSION.xlsx


  attachAssetMetadata \
    $WORKSPACE_DIR/01_extracted/ae-inventory-index-setup-inventory-$INVENTORY_INDEX_VERSION.xlsx \
    ii-setup "Inventory Index - Setup" \
    "$INVENTORY_INDEX_VERSION" \
    "" \
    ""

  attachAssetMetadata \
    $WORKSPACE_DIR/01_extracted/ae-inventory-importer-service-inventory-$INVENTORY_INDEX_VERSION.xlsx \
    ii-importer "Inventory Index - Importer" "$INVENTORY_INDEX_VERSION" "" ""
  attachAssetMetadata \
    $WORKSPACE_DIR/01_extracted/ae-inventory-query-service-inventory-$INVENTORY_INDEX_VERSION.xlsx \
    ii-query-service "Inventory Index - Query Service" "$INVENTORY_INDEX_VERSION" "" ""

  prepareInventories \
    $WORKSPACE_DIR/01_extracted/ae-inventory-index-setup-inventory-$INVENTORY_INDEX_VERSION.xlsx \
    $WORKSPACE_DIR/02_prepared/ae-inventory-index-setup-inventory-$INVENTORY_INDEX_VERSION.xlsx \
    $WORKBENCH_DIR/scripts/prepare.kts
  prepareInventories \
    $WORKSPACE_DIR/01_extracted/ae-inventory-query-service-inventory-$INVENTORY_INDEX_VERSION.xlsx \
    $WORKSPACE_DIR/02_prepared/ae-inventory-query-service-inventory-$INVENTORY_INDEX_VERSION.xlsx \
    $WORKBENCH_DIR/scripts/prepare.kts
  prepareInventories \
    $WORKSPACE_DIR/01_extracted/ae-inventory-importer-service-inventory-$INVENTORY_INDEX_VERSION.xlsx \
    $WORKSPACE_DIR/02_prepared/ae-inventory-importer-service-inventory-$INVENTORY_INDEX_VERSION.xlsx \
    $WORKBENCH_DIR/scripts/prepare.kts

  portfolioUpload \
    $WORKSPACE_DIR/02_prepared/ae-inventory-index-setup-inventory-$INVENTORY_INDEX_VERSION.xlsx \
    metaeffekt-examples \
    inventory-index:$INVENTORY_INDEX_VERSION \
    index-setup \
    $INVENTORY_INDEX_VERSION
  portfolioUpload \
    $WORKSPACE_DIR/02_prepared/ae-inventory-query-service-inventory-$INVENTORY_INDEX_VERSION.xlsx \
    metaeffekt-examples \
    inventory-index:$INVENTORY_INDEX_VERSION \
    query-service \
    $INVENTORY_INDEX_VERSION
  portfolioUpload \
    $WORKSPACE_DIR/02_prepared/ae-inventory-importer-service-inventory-$INVENTORY_INDEX_VERSION.xlsx \
    metaeffekt-examples \
    inventory-index:$INVENTORY_INDEX_VERSION \
    importer-service \
    $INVENTORY_INDEX_VERSION

  # Only required once, as the pulled report contains the information of all inventory index input inventories.
  portfolioDownload \
    $WORKSPACE_DIR/03_aggregated/portfolio \
    metaeffekt-examples \
    Reports:SNAPSHOT \
    metaeffekt-examples \
    report

  # Enrich with results from portfolio manager
  enrichInventoryWithReference \
    $WORKSPACE_DIR/02_prepared/ae-inventory-index-setup-inventory-$INVENTORY_INDEX_VERSION.xlsx \
    $WORKSPACE_DIR/03_aggregated/ae-inventory-index-setup-inventory-$INVENTORY_INDEX_VERSION.xlsx \
    $WORKSPACE_DIR/03_aggregated/portfolio
  enrichInventoryWithReference \
    $WORKSPACE_DIR/02_prepared/ae-inventory-query-service-inventory-$INVENTORY_INDEX_VERSION.xlsx \
    $WORKSPACE_DIR/03_aggregated/ae-inventory-query-service-inventory-$INVENTORY_INDEX_VERSION.xlsx \
    $WORKSPACE_DIR/03_aggregated/portfolio
  enrichInventoryWithReference \
    $WORKSPACE_DIR/02_prepared/ae-inventory-importer-service-inventory-$INVENTORY_INDEX_VERSION.xlsx \
    $WORKSPACE_DIR/03_aggregated/ae-inventory-importer-service-inventory-$INVENTORY_INDEX_VERSION.xlsx \
    $WORKSPACE_DIR/03_aggregated/portfolio

  # Apply business case (in place)
  applyBusinessCase \
    $WORKSPACE_DIR/03_aggregated/ae-inventory-index-setup-inventory-$INVENTORY_INDEX_VERSION.xlsx \
    $WORKSPACE_DIR/07_grouped/setup/ae-inventory-index-setup-inventory-$INVENTORY_INDEX_VERSION.xlsx \
    $ENV_REFERENCE_INVENTORY_DIR
  applyBusinessCase \
    $WORKSPACE_DIR/03_aggregated/ae-inventory-query-service-inventory-$INVENTORY_INDEX_VERSION.xlsx \
    $WORKSPACE_DIR/07_grouped/setup/query-service/ae-inventory-query-service-inventory-$INVENTORY_INDEX_VERSION.xlsx \
    $ENV_REFERENCE_INVENTORY_DIR
  applyBusinessCase \
    $WORKSPACE_DIR/03_aggregated/ae-inventory-importer-service-inventory-$INVENTORY_INDEX_VERSION.xlsx \
    $WORKSPACE_DIR/07_grouped/setup/importer-service/ae-inventory-importer-service-inventory-$INVENTORY_INDEX_VERSION.xlsx \
    $ENV_REFERENCE_INVENTORY_DIR

  aggregateLicenses \
    $WORKSPACE_DIR/07_grouped/setup/query-service/ae-inventory-query-service-inventory-$INVENTORY_INDEX_VERSION.xlsx \
    $WORKSPACE_DIR/08_summarized/05_annex/licenses \
    $WORKSPACE_DIR/08_summarized/05_annex/components
  aggregateLicenses \
    $WORKSPACE_DIR/02_prepared/ae-inventory-query-service-inventory-$INVENTORY_INDEX_VERSION.xlsx \
    $WORKSPACE_DIR/08_summarized/05_annex/licenses \
    $WORKSPACE_DIR/08_summarized/05_annex/components
  aggregateLicenses \
    $WORKSPACE_DIR/02_prepared/ae-inventory-importer-service-inventory-$INVENTORY_INDEX_VERSION.xlsx \
    $WORKSPACE_DIR/08_summarized/05_annex/licenses \
    $WORKSPACE_DIR/08_summarized/05_annex/components

  enrichInventory \
    $WORKSPACE_DIR/03_aggregated/ae-inventory-index-setup-inventory-$INVENTORY_INDEX_VERSION.xlsx \
    $WORKSPACE_DIR/04_advised/ae-inventory-index-setup-advised-inventory-$INVENTORY_INDEX_VERSION.xlsx \
    $WORKSPACE_DIR/04_advised/tmp \
    setup \
    default \
    "Inventory Index - HEAD-SNAPSHOT" "Index Setup" ""
  enrichInventory  \
    $WORKSPACE_DIR/03_aggregated/ae-inventory-query-service-inventory-$INVENTORY_INDEX_VERSION.xlsx  \
    $WORKSPACE_DIR/04_advised/ae-inventory-query-service-advised-inventory-$INVENTORY_INDEX_VERSION.xlsx \
    $WORKSPACE_DIR/04_advised/tmp \
    query-service \
    default \
    "Inventory Index - HEAD-SNAPSHOT" "Query Service" ""
  enrichInventory  \
    $WORKSPACE_DIR/03_aggregated/ae-inventory-importer-service-inventory-$INVENTORY_INDEX_VERSION.xlsx  \
    $WORKSPACE_DIR/04_advised/ae-inventory-importer-service-advised-inventory-$INVENTORY_INDEX_VERSION.xlsx \
    $WORKSPACE_DIR/04_advised/tmp \
    importer-service \
    default \
    "Inventory Index - HEAD-SNAPSHOT" "Importer Service" ""

  createVulnerabilityAssessmentDashboard \
    $WORKSPACE_DIR/04_advised/ae-inventory-index-setup-advised-inventory-$INVENTORY_INDEX_VERSION.xlsx \
    $WORKSPACE_DIR/04_advised/ae-inventory-index-setup-advised-inventory-$INVENTORY_INDEX_VERSION.html \
    ii-setup \
    default
  createVulnerabilityAssessmentDashboard \
    $WORKSPACE_DIR/04_advised/ae-inventory-query-service-advised-inventory-$INVENTORY_INDEX_VERSION.xlsx \
    $WORKSPACE_DIR/04_advised/ae-inventory-query-service-advised-inventory-$INVENTORY_INDEX_VERSION.html  \
    ii-query-service \
    default
  createVulnerabilityAssessmentDashboard \
    $WORKSPACE_DIR/04_advised/ae-inventory-importer-service-advised-inventory-$INVENTORY_INDEX_VERSION.xlsx \
    $WORKSPACE_DIR/04_advised/ae-inventory-importer-service-advised-inventory-$INVENTORY_INDEX_VERSION.html \
    ii-importer-service \
    default

  # $1: input inventory dir
  # $2: output pdf file
  # $3: type (SDA)
  # $4: descriptor file
  # $5: language (en)
  # $6: reference inventory dir
  # $7: asset id
  # $8: asset name
  # $9: asset version
  # $10: product name
  # $11: product version
  # $12: watermark
  createSoftwareDistributionAnnex \
        $WORKSPACE_DIR/07_grouped \
        $WORKSPACE_DIR/08_summarized/05_annex/sda.pdf \
        "SDA" \
        $WORKBENCH_DIR/descriptors/asset-descriptor_GENERIC-software-distribution-annex.yaml \
        "en" \
        $ENV_REFERENCE_INVENTORY_DIR \
        "inventory-index" \
        "Inventory Index" \
        "0.1.0" \
        "Inventory Index" \
        "0.1.0" \
        "Inventory Index"


  # TODO: consider how this is done in a more aligned fashion; the target folders may be combined from different sources
  rm -rf $WORKSPACE_DIR/08_summarized
  mkdir -p $WORKSPACE_DIR/08_summarized
  mkdir -p $WORKSPACE_DIR/08_summarized/01_input
  mkdir -p $WORKSPACE_DIR/08_summarized/02_advised
  mkdir -p $WORKSPACE_DIR/08_summarized/03_dashboards
  cp $WORKSPACE_DIR/02_prepared/ae-*.xlsx $WORKSPACE_DIR/08_summarized/01_input
  cp $WORKSPACE_DIR/04_advised/ae-*.xlsx $WORKSPACE_DIR/08_summarized/02_advised
  cp $WORKSPACE_DIR/04_advised/ae-*.html $WORKSPACE_DIR/08_summarized/03_dashboards
  # cp $WORKSPACE_DIR/05_reported/ae-*.html $WORKSPACE_DIR/08_summarized/04_reports // not yet provided

  createOverview $WORKSPACE_DIR/08_summarized 01_input 02_advised 03_dashboards 04_reports $WORKSPACE_DIR/08_summarized/overview.html
}

part() {
  source_preload
  set_global_variables

  # setup
  update_mirror

  enrichInventory \
    $WORKSPACE_DIR/03_aggregated/ae-inventory-index-setup-inventory-$INVENTORY_INDEX_VERSION.xlsx \
    $WORKSPACE_DIR/04_advised/ae-inventory-index-setup-advised-inventory-$INVENTORY_INDEX_VERSION.xlsx \
    $WORKSPACE_DIR/04_advised/tmp \
    setup \
    default \
    "Inventory Index - HEAD-SNAPSHOT" "Index Setup" ""

  createVulnerabilityAssessmentDashboard \
    $WORKSPACE_DIR/04_advised/ae-inventory-index-setup-advised-inventory-$INVENTORY_INDEX_VERSION.xlsx \
    $WORKSPACE_DIR/04_advised/ae-inventory-index-setup-advised-inventory-$INVENTORY_INDEX_VERSION.html \
    ii-setup \
    default

}

main "$@"
#part "$@"