# sonarqube

Helm wrapper for SonarQube Community Build `26.12.0.136340`. Each release gets its own CloudNativePG (CNPG) database. Jenkins installs the wrapper on the dev cluster from a trusted branch.

This document describes the configuration in this repository. It does not record a live deployment, a tested startup or a completed analysis.

## Contents

| Path | Purpose |
|---|---|
| `Jenkinsfile` | Loads `jenkins-shared-library@1.2.0` and calls `clusterConfigurablePipeline()`. |
| `project-pipeline-config.yaml` | Jenkins project settings. |
| `charts/Chart.yaml` | Wrapper chart `sonarqube` and its two pinned dependencies. |
| `charts/values.yaml` | Production defaults (`activeProfile: prod`). |
| `charts/overrides.yaml` | Dev overrides that Jenkins applies during install. |
| `charts/templates/ingressroute.yaml` | Optional Traefik `IngressRoute`. |
| `charts/templates/networkpolicy.yaml` | Production `NetworkPolicy` for the SonarQube Pod. |
| `charts/ci/all-on-values.yaml` | Render fixture for CI only. |
| `charts/tests/` | Helm unit tests. |

## Pinned dependencies

| Dependency | Version | Repository |
|---|---|---|
| `sonarqube` | `2026.6.1000` | `https://SonarSource.github.io/helm-chart-sonarqube` |
| `cnpg-cluster` | `0.2.0-main-60e1817-6` | `oci://ghcr.io/raulstechtips/charts` |

The upstream chart's `appVersion` of `2026.6.0` is the paid Server version. This wrapper sets `sonarqube.community.enabled: true` and `sonarqube.community.buildNumber: "26.12.0.136340"`, so it runs the Community Build image. Do not set `sonarqube.edition` or `sonarqube.image.tag`.

## What the chart deploys

- One SonarQube StatefulSet replica named `sonarqube`, behind a `ClusterIP` Service on port `9000`.
- A dedicated CNPG cluster named `sonarqube-cnpg-cluster`, with database and owner `app`.
- A `ReadWriteOnce` Longhorn volume for SonarQube data: `30Gi` in production and `32Gi` in dev to preserve the existing claim. CNPG uses separate volumes.
- The production Sonar container requests 2 CPUs and `4Gi` memory with a `9Gi` memory limit. Dev requests `500m` CPU and `2Gi` memory with a `5Gi` memory limit. Neither profile sets a CPU limit or requires custom node labels.
- An init container `install-branch-plugin` that copies the plugin and web files from its pinned image.
- In the `prod` profile only, a `NetworkPolicy` named `sonarqube-sonarqube`.
- An optional `IngressRoute`. It is off by default.

The upstream ingress, HTTPRoute and network policy stay off. The wrapper owns the route and the policy.

### Branch plugin

The plugin is the third-party `mc1arke/sonarqube-community-branch-plugin` version `26.12.0`. SonarSource does not maintain or support it.

Set the installer image tag and digest in `charts/values.yaml` under `sonarqube.extraInitContainers`. Select a release compatible with the official SonarQube runtime. Jenkins discovers the installer image in the rendered chart and passes that digest to its Trivy image scan. No separate scan inventory is required.

The installer copies the JAR to `extensions/plugins/sonarqube-community-branch-plugin.jar` on the data volume. Both JVM agents use this stable filename. It copies the matching web files to an `emptyDir` that the main container mounts read-only at `/opt/sonarqube/web`. The installer needs no GitHub download at startup.

In prod, the SonarQube Pod can reach GitHub and its release assets through the default public IPv4 egress rule on TCP 443. The rule is not limited to GitHub. `networkPolicy.publicEgress.except` excludes private, loopback and link-local ranges.

## Keycloak SAML login

The chart does not configure SAML. Configure it in the SonarQube UI after bootstrap, under **Administration > Configuration > General Settings > Authentication > SAML**.

1. Identity provider certificate — from the command line

This command copies the Keycloak realm signing certificate from its SAML metadata. Paste it into SonarQube’s Identity provider certificate field.

```sh
curl -fsS 'https://keycloak.prod.raulstechtips.dev/realms/raulstechtips/protocol/saml/descriptor' |
   xmllint --xpath 'normalize-space((//*[local-name()="KeyDescriptor" and @use="signing"]//*[local-name()="X509Certificate"])[1])' - |
   pbcopy
```

2. Service provider private key — convert the download to PKCS#8

The handles both PEM and a Base64 download without PEM headers. It copies the result as one line without printing the key or writing a second file.

```sh
(
   set -e
   set -o pipefail
   key="$HOME/Downloads/private.key"

   if grep -q '^-----BEGIN ' "$key"; then
      openssl pkcs8 -topk8 -nocrypt -in "$key"
   else
      tr -d '[:space:]' < "$key" |
      openssl base64 -d -A |
      openssl pkcs8 -topk8 -nocrypt -inform DER
   fi | tr -d '\r\n' | pbcopy
) && echo "Private key copied. Paste it into Sonar."
```
