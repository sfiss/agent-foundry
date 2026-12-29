# Agent Foundry — Paseo deployment, SBX kits and software trust

**Status:** Proposed architecture and evaluation plan; not a security certification or tested installation recipe.

## 1. Architectural decision

Use a self-built, version-pinned SBX mixin kit to distribute Paseo. Agent Foundry retains ownership of provisioning, lifecycle, policy and canonical domain concepts. Paseo remains a replaceable orchestration adapter. Multiple agent sessions existed before Paseo; a kit does not change that execution model.

Build software once in an isolated builder, review it, promote an immutable artifact, and compose project sandboxes from approved artifacts. Avoid fetching npm dependencies at sandbox startup. Use one Paseo daemon per project SBX by default, with multiple personas and optional worktrees. Separate sandboxes when trust boundaries differ.

## 2. Threat model

| Threat | Control | Residual risk |
|---|---|---|
| Compromised npm publisher | Exact version, provenance review, quarantine | Authorized publisher may be compromised |
| Malicious transitive dependency | Lockfile, dependency diff, review, scanning | Unknown malicious behavior |
| Install lifecycle scripts | Disable by default; review exceptions | Build and runtime code can still execute |
| Compromised CI or base image | Pin source and base digests; isolated builder; attestations | Compromised trusted inputs |
| Registry replacement | Digest pinning and signature verification | Initially malicious artifact |
| Automatic updates | Explicit promotion only | Delayed security fixes |
| Malicious plugin or MCP server | Separate approval and least privilege | Approved code can still misbehave |
| Malicious skill or persona | Review instructions and executable scripts | Prompt injection and unsafe tool use |
| Runtime exfiltration | Enforced egress restrictions and scoped credentials | Allowed destinations may be abused |
| Host compromise | SBX boundary, no host socket or sensitive mounts | Sandbox escape or unsafe integration |

Open source, self-hosting, signatures, lockfiles and vulnerability scans are useful signals, not proof of safety. A malicious daemon can access whatever its runtime identity can access. SBX does not protect secrets intentionally placed inside it. Worktrees are not security boundaries.

## 3. Installation alternatives

| Approach | Assessment |
|---|---|
| Unpinned npx or global npm on trusted host | Avoid |
| Pinned npm in disposable SBX | Reasonable evaluation |
| Local npm install with committed lockfile | Better controlled evaluation |
| Source build | More control, still depends on npm and build tooling |
| Official OCI image pinned by digest | Candidate input, verify provenance |
| Community SBX kit | Reference implementation; review first |
| Own signed, reviewed SBX kit | Preferred regular deployment |

Official references: [Paseo repository](https://github.com/getpaseo/paseo), [installation](https://github.com/getpaseo/paseo/blob/main/public-docs/installation.md), [npm package](https://www.npmjs.com/package/@getpaseo/cli), [releases](https://github.com/getpaseo/paseo/releases), [security policy](https://github.com/getpaseo/paseo/security), [Docker documentation](https://docs.docker.com/).

### Preliminary assessment

Earlier discussion identified a public repository, Apache-2.0 licensing, lockfile, security policy and release infrastructure. Artifact provenance, complete dependency tree, independent audit, reproducibility, SBOM availability and image signatures remain unverified here. Do not treat earlier observations as current release approval.

### Controlled npm evaluation

Run in a disposable environment without real repositories or credentials. Select an existing stable release after comparing npm metadata and GitHub source; no particular version is approved by this document.

```bash
npm view @getpaseo/cli dist-tags --json
npm view @getpaseo/cli versions --json
VERSION='<reviewed-version>'
npm view "@getpaseo/cli@$VERSION" repository dependencies scripts dist --json
npm pack "@getpaseo/cli@$VERSION" --ignore-scripts
tar -tzf "getpaseo-cli-$VERSION.tgz"
sha256sum "getpaseo-cli-$VERSION.tgz"
mkdir -p ~/opt/paseo && cd ~/opt/paseo
npm init -y
npm install --package-lock-only --ignore-scripts --save-exact "@getpaseo/cli@$VERSION"
npm ci --ignore-scripts
npm audit
npm audit signatures
npm ls --all
npm sbom --sbom-format cyclonedx > sbom.json
# Only after review:
./node_modules/.bin/paseo --help
./node_modules/.bin/paseo
```

A hash recorded after download is not independent authentication. Compare against trusted metadata and verify available attestations. Audit commands detect known issues, not all malware. Ignoring scripts may break native dependencies; review required scripts before enabling them. Disable hosted relay and automatic updates where supported; verify actual configuration and network behavior.

## 4. SBX kit strategy

The community [skycoder42/sbx-kit-paseo](https://hub.docker.com/r/skycoder42/sbx-kit-paseo) was previously identified as a mixin with a dedicated Node runtime, pinned Paseo, boot lifecycle, loopback binding, SSH access and claimed signing/provenance. Earlier discussion also identified automatic plugin installation and enablement at startup. These details need rechecking against the exact kit revision. Use as reference rather than adopting unchanged; do not assume signatures have been verified.

A minimal own kit should contain only the reviewed runtime, its dependencies, startup lifecycle and hardened defaults. No project secrets, repositories, infrastructure credentials or automatic community plugin installation. Keep persona definitions separate from the orchestration runtime.

```text
kits/paseo/
  paseo.yaml
  paseo.dockerfile
  package.json
  package-lock.json
  start-paseo.sh
  config.json
  README.md
  security/
    sbom.cdx.json
    scan-report.json
    provenance.json
    approved-artifacts.yaml
```

Illustrative Dockerfile skeleton (not a complete v3 kit):

```dockerfile
FROM node:24-bookworm-slim AS build
WORKDIR /opt/paseo
COPY package.json package-lock.json ./
RUN npm ci --omit=dev --ignore-scripts
FROM scratch
COPY --from=build /opt/paseo /opt/paseo
COPY --from=build /usr/local/bin/node /opt/paseo/bin/node
COPY --chmod=0755 start-paseo.sh /opt/paseo/start-paseo.sh
```

Pin the actual base image and build frontend by digest. Verify Node shared libraries, native dependencies, architecture compatibility, PATH, executable links, kit descriptor and lifecycle semantics. The scratch payload is not a standalone runnable image. The startup script must not fetch packages or overwrite policy. Verify the actual installed SBX CLI syntax before using the following previously discussed illustrative commands:

```bash
sbx run codex --name agent-foundry-dev --kit ./kits/paseo
sbx run codex --name agent-foundry-dev --kit registry.example.com/agent-foundry/paseo@sha256:<digest>
```

```yaml
# Illustrative sbxenv.yaml composition
kits:
  - registry.example.com/agent-foundry/paseo@sha256:<digest>
```

Local kit builds may execute through the host Docker engine; use a disposable VM or isolated builder without production credentials. Evaluate any privileged kit-builder workload separately. Do not grant the runtime sandbox access to the host Docker socket.

## 5. Supply-chain architecture

```mermaid
flowchart TD
  U[Upstream source and registries] --> Q[Isolated acquisition and build]
  Q --> V[Verify provenance, lock dependencies, scan, test]
  V --> G{Approval gate}
  G -->|Reject| X[Quarantine]
  G -->|Approve| R[Internal immutable artifact registry]
  R --> P[Agent Foundry provisioning]
  P --> A[Project A SBX]
  P --> B[Project B SBX]
  P --> C[Project C SBX]
```

```mermaid
flowchart LR
  S[Source revision] --> B[Isolated build]
  D[Locked dependencies and pinned base] --> B
  B --> K[Kit artifact digest]
  K --> E[SBOM, scan, provenance and test evidence]
  E --> A[Approval record]
  A --> R[Approved registry]
  R --> V[Deployment verification]
  V --> SBX[Runtime sandbox]
```

Build and runtime trust domains must be distinct. Signing credentials should not be exposed to untrusted build scripts; sign or attest after the appropriate verification gate. Enforce signer identity and artifact digest at deployment rather than merely publishing signatures.

## 6. Composable architecture

| Proposed kit | Responsibility |
|---|---|
| af-paseo | Optional orchestration adapter |
| af-codex | Codex harness |
| af-claude | Claude Code harness |
| af-opencode | OpenCode harness |
| af-dev-tools | Development tools |
| af-personas | Reviewed prompts and skills |
| af-observability | Monitoring and logging |
| af-security | Supporting security configuration, not sole enforcement |

These are proposed names, not existing packages. Infrastructure policy must be enforced independently of the kit. Composition must validate conflicts, capabilities and compatibility across kits.

```mermaid
flowchart TD
  F[Agent Foundry control plane] --> P[Provisioning and policy enforcement]
  R[Approved artifact registry] --> P
  P --> S[Project SBX]
  subgraph Runtime[Project runtime]
    S --> K[Composed kits]
    K --> H[Agent harnesses and tools]
    K --> O[Optional Paseo daemon]
    O --> A[Architect session]
    O --> I[Implementer session]
    O --> W[Reviewer session]
    H --> D[Direct CLI execution alternative]
    A --> C[Shared checkout]
    I --> T[Optional worktree]
    W --> T
  end
```

## 7. Ontology extension

Extends the existing persona/session ontology; does not replace it. The canonical model is owned by Agent Foundry, not Paseo or Docker.

| Concept | Identity and semantics |
|---|---|
| SoftwareComponent | Stable logical identity, e.g. Paseo or Node.js |
| ComponentVersion | Specific upstream version and source revision; not sufficient to identify bytes |
| Artifact | Immutable distributable bytes identified by digest; platform-specific where relevant |
| Kit | Logical reusable software composition unit |
| KitVersion | Versioned kit definition, component selections and declared capabilities |
| KitComposition | Resolved ordered set of kit artifacts for a sandbox |
| BuildExecution | Recorded build event with inputs, environment and outputs |
| DependencyLock | Immutable resolved dependency graph and integrity metadata |
| SBOM | Inventory associated with a specific artifact |
| ProvenanceAttestation | Verifiable statement about artifact origin and build |
| Signature | Cryptographic binding to artifact and signer identity |
| ScanReport | Time-stamped findings and scanner/database versions |
| SupplyChainPolicy | Versioned rules for acquisition, verification and promotion |
| ApprovalRecord | Decision for artifact digest, policy version, scope and evidence; revocable |
| ArtifactRegistry | Storage and retrieval of artifacts and associated evidence |
| DeploymentRecord | Actual artifact digests installed in a particular sandbox |
| RuntimePolicy | Enforced execution, network, filesystem and credential restrictions |
| TrustDomain | Boundary defining permitted data, identities and execution privileges |

The first five supply-chain concepts proposed earlier were SoftwareComponent, ComponentVersion, Artifact, SupplyChainPolicy and ApprovalRecord. The additional concepts above formalize kit composition, evidence and deployment. They are proposed design choices, not an implemented schema.

```mermaid
erDiagram
  SOFTWARE_COMPONENT ||--o{ COMPONENT_VERSION : releases
  COMPONENT_VERSION }o--o{ ARTIFACT : represented_by
  KIT ||--o{ KIT_VERSION : versions
  KIT_VERSION }o--o{ COMPONENT_VERSION : selects
  KIT_VERSION ||--o{ ARTIFACT : packaged_as
  BUILD_EXECUTION }o--o{ ARTIFACT : produces
  BUILD_EXECUTION }o--o{ DEPENDENCY_LOCK : consumes
  ARTIFACT ||--o{ SBOM : described_by
  ARTIFACT ||--o{ PROVENANCE_ATTESTATION : attested_by
  ARTIFACT ||--o{ SIGNATURE : signed_by
  ARTIFACT ||--o{ SCAN_REPORT : scanned_by
  ARTIFACT ||--o{ APPROVAL_RECORD : evaluated_by
  SUPPLY_CHAIN_POLICY ||--o{ APPROVAL_RECORD : governs
  ARTIFACT_REGISTRY }o--o{ ARTIFACT : stores
  KIT_COMPOSITION }o--o{ ARTIFACT : resolves
  KIT_COMPOSITION ||--o{ DEPLOYMENT_RECORD : deployed_as
  SANDBOX ||--o{ DEPLOYMENT_RECORD : receives
  TRUST_DOMAIN ||--o{ SANDBOX : contains
  RUNTIME_POLICY ||--o{ SANDBOX : governs
  SANDBOX ||--o{ AGENT_SESSION : hosts
  PERSONA ||--o{ AGENT_SESSION : specializes
```

### Invariants

- A component version is not an artifact digest; multiple builds or platforms can produce different artifacts.
- Approval applies to exact bytes, scope and policy version, not a mutable tag or component name.
- Deployment records capture resolved artifacts, not just requested versions.
- Revocation prevents future deployment and triggers review of existing installations.
- A kit declares capabilities; effective permissions are independently enforced and recorded.
- Persona and session identities remain independent of kit and orchestrator identity.
- No secrets in reusable kit layers, build arguments, SBOMs or public attestations.

### Example component policy (proposed YAML)

```yaml
id: paseo
type: orchestration-adapter
source:
  repository: https://github.com/getpaseo/paseo
  commit: '<approved-commit>'
distribution:
  package: '@getpaseo/cli'
  version: '<approved-version>'
  integrity: '<verified-integrity>'
kit:
  artifact: '<approved-oci-digest>'
supply_chain:
  lockfile: supply-chain/lockfiles/paseo.lock.json
  provenance_required: true
  lifecycle_scripts: reviewed-only
  automatic_updates: false
  approval_required: true
execution:
  location: sandbox
  root: false
  host_docker_socket: false
  host_home_mount: false
network:
  relay: disabled
  ingress: authenticated-private-only
  egress: restricted
approval:
  status: pending
```

## 8. Promotion and updates

```mermaid
stateDiagram-v2
  [*] --> Candidate
  Candidate --> Quarantined
  Quarantined --> Reviewed
  Reviewed --> Tested
  Tested --> Approved
  Reviewed --> Rejected
  Tested --> Rejected
  Approved --> Deployed
  Approved --> Revoked
  Deployed --> Revoked
  Deployed --> Superseded
```

Routine releases may wait 7–14 days before promotion as an additional heuristic, not a guarantee. Expedite critical security fixes. Compare dependency and capability changes, test in disposable SBX, record approval, roll out gradually and retain a previous approved artifact for rollback. Review rollback compatibility with persistent daemon data. Reassess approvals when new vulnerabilities or compromise reports emerge.

Tools to evaluate: npm audit and signatures, Syft, Grype, Trivy, OSV-Scanner, Cosign, OpenSSF Scorecard and Socket. Pin and review the tools themselves. None guarantees malware detection.

## 9. Runtime hardening and clients

- [ ] Non-root daemon; no host socket, host home mount or privileged runtime.
- [ ] Bind daemon to loopback where practical; authenticated SSH tunnel or private connectivity; verify daemon authentication.
- [ ] Disable hosted relay and automatic updates where supported; verify no unexpected outbound traffic.
- [ ] Restrict egress while allowing necessary model endpoints; use scoped credentials and test with synthetic data first.
- [ ] Exclude community plugins and unnecessary MCP servers initially; approve skills and scripts separately.
- [ ] Explicit approval policies for sensitive agent actions; verify delegation does not bypass them.
- [ ] Prefer a verified self-hosted web client initially; review desktop daemon and Android distribution separately. Browser clients are not risk-free.
- [ ] Verify runtime does not download dependencies or plugins at boot.
- [ ] Monitor resource contention, shared credentials, filesystem and process access among sessions.

## 10. Acceptance criteria and open questions

For a personal proof of concept: isolated build, pinned dependencies, reviewed kit, disposable SBX, no real credentials or sensitive source. For company data: enforce organizational policy, artifact approval and provenance, network and credential restrictions, verified runtime behavior and incident response. A signed kit alone is not enough.

- [ ] Confirm exact current SBX v3 descriptor, mixin syntax, lifecycle user and signature enforcement support.
- [ ] Audit community kit source and compare with minimal own implementation.
- [ ] Verify actual Paseo npm provenance, resolved dependency tree, lifecycle scripts and image signatures.
- [ ] Test whether installation works with scripts disabled and verify Node runtime dependencies.
- [ ] Test daemon boot, persistence, authentication, private connectivity and disabled relay/update behavior.
- [ ] Test multiple heterogeneous sessions, worktrees, persona-specific skills and enforced permissions.
- [ ] Test artifact revocation, rebuild, rollback and sandbox recreation.

## 11. Final architecture principle

Kits define what software is installed; sandboxes define where it executes and the trust boundary; worktrees separate concurrent development; sessions separate conversations; personas define specialization; Paseo provides optional orchestration; Agent Foundry owns composition, trust, policy and lifecycle.

This document consolidates the preceding supply-chain and kit discussions. No new source audit, installation, signature verification or diagram rendering was performed. Commands and schemas are illustrative until validated against the installed versions. The proposed ontology deliberately adds explicit artifact and evidence identities rather than equating a version with trust.
