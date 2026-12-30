# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

### Changed

- Dependency updates
  - Upgrade `jenkins-shared-library` from `1.3.0` to `2.1.1`.

- Dependency updates
  - Upgrade the `cnpg-cluster` chart from `1.0.2` to `1.1.1`.

- Dependency updates
  - Upgrade the `cnpg-cluster` chart from `1.0.1` to `1.0.2`.

### Fixed

- [DEVSECOPS-31](https://raulstechtips.atlassian.net/browse/DEVSECOPS-31)
  - Check the image name in the chart tests, but not its exact version. A version update no longer fails the tests.

## [1.0.3] - 2026-12-27

### Changed

- Dependency updates
  - Upgrade `jenkins-shared-library` from `1.2.0` to `1.3.0`.
  - Upgrade the `sonarqube` chart from `2026.6.1000` to `2026.6.1001`.

## [1.0.2] - 2026-12-26

### Changed

- [DEVSECOPS-251](https://raulstechtips.atlassian.net/browse/DEVSECOPS-251)
  - Open a `cluster-config` pull request for `argo/prod/sonarqube.yaml` on each release (`argo-deploy`, `argo-release-targets`), and turn off the Helm install on dev (`helm-install`).

## [1.0.1] - 2026-12-26

### Changed

- [DEVSECOPS-251](https://raulstechtips.atlassian.net/browse/DEVSECOPS-251)
  - Upgrade the `cnpg-cluster` chart from `1.0.0` to `1.0.1`. The database certificate is now valid for 90 days instead of 1 year.

## [1.0.0] - 2026-12-25

### Added

- [DEVSECOPS-250](https://raulstechtips.atlassian.net/browse/DEVSECOPS-250)
  - Enable the Jenkins package upload stage for the SonarQube Helm chart in GHCR.
  - Install the branch plugin and matching web files from one digest-pinned init image that Jenkins discovers in the rendered chart.
  - Route the exact SAML callback on the Sonar host to SonarQube ahead of the shared oauth2-proxy route.
  - Generate Sonar's monitoring passcode on install and reuse the Kubernetes Secret on Helm upgrades.
  - Add production and dev resource profiles without CPU limits or custom node labels, with three Longhorn replicas in production and one in dev for the Sonar volume.
  - Add the README with operator prerequisites, admin bootstrap, readiness checks and Keycloak SAML setup.
  - Add the Jenkins pipeline on `jenkins-shared-library@1.1.0` with Helm tests, Trivy and OpenGrep scans and a dev install that uses `overrides.yaml`.
  - Add dev overrides with one CNPG instance, `longhorn-storage-class-replicas-1` storage and the `sonar.dev.raulstechtips.dev` host.
  - Add a production NetworkPolicy that allows Traefik ingress on port 9000, DNS, CNPG on port 5432 and public HTTPS egress on port 443. The public rule excludes private, loopback and link-local IPv4 ranges.
  - Add a Traefik HTTPS route enabled in dev with shared ingress class and entry point defaults.
  - Add a dedicated CNPG database `sonarqube-cnpg-cluster` with JDBC credentials from its generated Secret.
  - Add the SonarQube Community Build `26.12.0.136340` wrapper chart on upstream chart `2026.6.1000`.

### Changed

- [DEVSECOPS-250](https://raulstechtips.atlassian.net/browse/DEVSECOPS-250)
  - Upgrade `jenkins-shared-library` from `1.1.0` to `1.2.0`.

[Unreleased]: https://github.com/raulstechtips/sonarqube/compare/1.0.3...HEAD
[1.0.3]: https://github.com/raulstechtips/sonarqube/compare/1.0.2...1.0.3
[1.0.2]: https://github.com/raulstechtips/sonarqube/compare/1.0.1...1.0.2
[1.0.1]: https://github.com/raulstechtips/sonarqube/compare/1.0.0...1.0.1
[1.0.0]: https://github.com/raulstechtips/sonarqube/releases/tag/1.0.0
