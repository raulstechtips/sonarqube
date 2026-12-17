# sonarqube

Helm wrapper for SonarQube Community Build `26.12.0.136340`. Each release gets its own CloudNativePG (CNPG) database. Jenkins installs the wrapper on the dev cluster from a trusted branch.

This document describes the configuration in this repository. It does not record a live deployment, a tested startup or a completed analysis.

## Contents

| Path | Purpose |
|---|---|
| `Jenkinsfile` | Loads `jenkins-shared-library@1.0.0` and calls `clusterConfigurablePipeline()`. |
| `project-pipeline-config.yaml` | Jenkins project settings. |
| `charts/Chart.yaml` | Wrapper chart `sonarqube-wrapper` and its two pinned dependencies. |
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
- A persistent volume of `32Gi` with `ReadWriteOnce` access for SonarQube data.
- An init container `install-branch-plugin` that downloads and verifies the community branch plugin.
- In the `prod` profile only, a `NetworkPolicy` named `sonarqube-sonarqube`.
- An optional `IngressRoute`. It is off by default.

The upstream ingress, HTTPRoute and network policy stay off. The wrapper owns the route and the policy.

### Database connection

SonarQube connects as user `app`. It reads the password from Secret `sonarqube-cnpg-cluster-app`, key `password`. CNPG creates this Secret, so no database password is in the values.

| Profile | `sonarqube.jdbcOverwrite.jdbcUrl` |
|---|---|
| prod | `jdbc:postgresql://sonarqube-cnpg-cluster-rw:5432/app?sslmode=verify-full&sslrootcert=/etc/sonarqube/db-ca/ca.crt` |
| dev | `jdbc:postgresql://sonarqube-cnpg-cluster-rw:5432/app?sslmode=require` |

In prod, the Pod mounts only the `ca.crt` key of Secret `raulstechtips-internal-ca-key-pair` at `/etc/sonarqube/db-ca`. The CA private key is not mounted. CNPG TLS in prod also needs the `ClusterIssuer` `raulstechtips-internal-ca-issuer`.

### Branch plugin

The plugin is the third-party `mc1arke/sonarqube-community-branch-plugin` version `26.12.0`. SonarSource does not maintain or support it.

The init container uses `docker.io/curlimages/curl:8.17.0`, pinned by digest. It downloads the JAR and `sonarqube-webapp.zip` over HTTPS only, then checks both SHA-256 sums before it installs either file:

| Asset | SHA-256 |
|---|---|
| `sonarqube-community-branch-plugin-26.12.0.jar` | `7e2e3231ffb9562b90cbf52957ca1e0c7ff1d2b46c8ab7ebfa397b285e29b48c` |
| `sonarqube-webapp.zip` | `10cb924e61bb35359ee05c63093fa3ace1b368fe36a8f310d3acdbc45dc16c00` |

The JAR goes into `extensions/plugins` on the data volume. The web ZIP is extracted into an `emptyDir` and mounted read-only at `/opt/sonarqube/web`. `sonar.web.javaAdditionalOpts` and `sonar.ce.javaAdditionalOpts` load the JAR as a Java agent. If you change the plugin version, change the JAR name, both agent paths and both checksums together.

The Pod needs HTTPS egress to GitHub and its asset redirect hosts. In prod, no HTTPS egress is allowed by default. Add approved `ipBlock` entries to `networkPolicy.pluginHttpsEgress`, or use an approved mirror.

### Security settings

All containers run as UID `1000`, GID `0`, non-root, with the `RuntimeDefault` seccomp profile, no privilege escalation and all capabilities dropped. The init container also has a read-only root filesystem. `initSysctl` and `initFs` are off, so the chart does not change node settings. Elasticsearch bootstrap checks stay on. The service account token is not mounted.

### Production network policy

The policy selects Pods with `app: sonarqube` and `release: sonarqube`. It allows:

- Ingress on TCP `9000` from Pods with `app.kubernetes.io/name: traefik` in namespace `traefik`.
- Egress to `kube-dns` in `kube-system` on TCP and UDP `53`.
- Egress to the CNPG Pods on TCP `5432`.
- Egress on TCP `443` only to the entries in `networkPolicy.pluginHttpsEgress`.

The same selector must be in `cnpg-cluster.networkPolicy.clients`. The render fails if it is missing. The render also fails if the wrapper and CNPG use different profiles. Set the profile with `global.activeProfile`.

### Route

| Key | Prod value (`values.yaml`) | Dev value (`overrides.yaml`) |
|---|---|---|
| `ingressRoute.enabled` | `false` | `false` |
| `ingressRoute.host` | `sonar.prod.raulstechtips.dev` | `sonar.dev.raulstechtips.dev` |
| `ingressRoute.tlsSecretName` | `prod-raulstechtips-tls` | `dev-raulstechtips-tls` |
| `ingressRoute.ingressClass` | `traefik-external` | `traefik-external` |
| `ingressRoute.entryPoints` | `[websecure]` | `[websecure]` |

The route sends traffic to Service `sonarqube` on port `9000`. The render fails if `ingressRoute.enabled` is `true` and `ingressRoute.adminPasswordRotated` is not `true`. This gate keeps the default admin account off the public route.

## Operator prerequisites

Do these steps before the first install. None of them is done by the chart or by Jenkins.

1. Create namespace `sonarqube` on the dev cluster. Jenkins does not create it.
2. Make sure the CNPG operator and its CRDs are installed.
3. Make sure StorageClass `longhorn-storage-class-replicas-1` exists on dev. Choose an approved StorageClass for prod.
4. Label each prepared node with `sonarqube=true`. The chart schedules SonarQube only on these nodes.
5. On each prepared node, set `vm.max_map_count` to `524288` or more and `fs.file-max` to `131072` or more. The container must get at least `131072` file descriptors and `8192` threads.
6. Make sure the nodes can pull the SonarQube and curl images, and that Jenkins can pull both chart dependencies.
7. Create Secret `sonarqube-monitoring-passcode` in namespace `sonarqube` with a nonempty key `SONAR_WEB_SYSTEMPASSCODE`. Use your approved secret delivery method. Do not write the value to Git, CI values or a file on disk. This passcode is not the admin password and not a scanner token.
8. For prod only: make sure Secret `raulstechtips-internal-ca-key-pair` and `ClusterIssuer` `raulstechtips-internal-ca-issuer` exist.
9. Before you enable the route: make sure DNS, the TLS Secret in namespace `sonarqube`, and the Traefik controller and CRDs exist.

## Jenkins dev install

`project-pipeline-config.yaml` sets:

| Key | Value |
|---|---|
| `project-name` | `sonarqube` |
| `project-namespace` | `sonarqube` |
| `helm-overrides` | `[overrides.yaml]` |
| `pipeline-steps.helm-test` | `true` |
| `pipeline-steps.trivy-scan` | `true` |
| `pipeline-steps.opengrep-scan` | `true` |
| `pipeline-steps.helm-install` | `true` |
| `pipeline-steps.helm-clean-install` | `false` |

Image build, chart upload and Argo deploy are not enabled. The wrapper uses the upstream image, so do not set `helm-image-tag-path`.

Use the ordinary branch build `feature/DEVSECOPS-250-sonarqube` for this install. Do not run another eligible branch or PR job against the same release. Main and release builds do not install through this step. The library gets the dev kubeconfig from Infisical and runs the equivalent of:

```sh
helm upgrade -i sonarqube . -f overrides.yaml -n sonarqube --wait --timeout 10m
```

Know these effects before you start a build:

- The release stays running after the build. Nothing removes it automatically.
- A failed or timed-out install does not roll back.
- Every branch build that installs this wrapper writes to the same release. Use only one trusted branch for dev installs.
- Do not let another Helm release or Argo application manage the same objects.
- Keep `helm-clean-install: false`. A clean install first uninstalls the release. This stops SonarQube and can remove the database resources that the chart manages.

Removing the release is a separate step that needs operator approval. Plan database and PVC retention first.

## Bootstrap without exposing the default admin

SonarQube starts with a default `admin` account. Keep the route off until you change its password.

1. Install with `ingressRoute.enabled: false`. This is the default.
2. Open an authorized port-forward to Service `sonarqube` on port `9000`:

   ```sh
   kubectl --context dev-k3s -n sonarqube port-forward svc/sonarqube 9000:9000
   ```

3. Log in at `http://localhost:9000` and change the admin password at once. Keep the new password in your password manager only.
4. Set `ingressRoute.enabled: true` and `ingressRoute.adminPasswordRotated: true` in the deployment values, then upgrade.

## Readiness checks

`helm --wait` does not prove that the application works. After an authorized install, check:

1. `helm status sonarqube -n sonarqube` and the events of the workloads.
2. The CNPG cluster `sonarqube-cnpg-cluster` is ready.
3. Pod `sonarqube-0` is ready, and the `install-branch-plugin` init container completed.
4. `GET /api/system/status` returns `"status":"UP"`.
5. One analysis of a non-main branch completes.

To check data retention, upgrade the same release again. Then make sure the database and the test project are still present.

## Keycloak SAML login

The chart does not configure SAML. Configure it in the SonarQube UI after bootstrap, under **Administration > Configuration > General Settings > Authentication > SAML**.

### Keycloak client

In realm `raulstechtips`, create a SAML client with these settings:

| Setting | Value |
|---|---|
| Client ID | `sonarqube` |
| Valid redirect URI (dev) | `https://sonar.dev.raulstechtips.dev/oauth2/callback/saml` |
| Valid redirect URI (prod) | `https://sonar.prod.raulstechtips.dev/oauth2/callback/saml` |
| Sign documents | On |
| Client signature required | On. Configure SonarQube to sign its requests. |

Add protocol mappers for login, name, email and groups. Set the groups mapper attribute name to `groups` and turn off the full group path. Keycloak publishes the realm metadata at:

`https://keycloak.prod.raulstechtips.dev/realms/raulstechtips/protocol/saml/descriptor`

### SonarQube settings

| Setting | Value |
|---|---|
| Application ID | `sonarqube` |
| Provider ID | Realm entity ID from the descriptor |
| SAML login URL | SSO URL from the descriptor |
| Identity provider certificate | Signing certificate from the descriptor |
| Group attribute | `groups` |

In SonarQube, create groups `raulstechtips-system-admins` and `raulstechtips-developers`. The names must match the Keycloak groups exactly, because SonarQube syncs membership by name. Give `raulstechtips-system-admins` the global Administer System permission.

### Public data and credentials

The identity provider certificate is public. You can copy it from the descriptor.

These values are credentials:

- The SonarQube admin password.
- The service provider private key, if you turn on request signing.
- The monitoring passcode.
- Scanner tokens for Jenkins.

For this client, configure the PKCS#8 service provider private key and its matching X.509 certificate in SonarQube. Configure Keycloak to trust that public certificate. It is not the realm signing certificate.

Enter credentials only in the SonarQube UI or through your secret delivery method. Do not commit them and do not write them to a file on disk.

## Local checks

```sh
cd charts
helm dependency build .
helm lint .
helm unittest .
helm template sonarqube . -n sonarqube -f overrides.yaml
helm template sonarqube . -n sonarqube -f ci/all-on-values.yaml
```

## Known limits

- Cluster readiness, node preparation, storage, DNS, TLS and network policy enforcement were not tested on a live cluster.
- No production Argo application exists for this wrapper. Production deployment is not part of this change.
- The plugin compatibility is based on the publisher's support statement for SonarQube `26.12`, not on a live test.
