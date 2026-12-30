## Next Todo: 12

## 11 Terraform: Upgrade Facebook Graph API from v21.0 to v22.0+ before 2027-01-21 (S)

Facebook notice: app "TiMaFe on Air" uses Graph API v21.0, which expires on 21 January 2027.
All calls must move to v22.0 or newer. Only used in the terraform cognito module:
- Bump the default of `fb_provider_version` in `terraform/modules/cognito/variables.tf` (currently `v21.0`)
- It drives api_version and the attributes/authorize/token URLs of the Cognito Facebook IdP in `terraform/modules/cognito/main.tf`
- Pick the latest supported version (https://developers.facebook.com/docs/graph-api/changelog), `tofu apply`, test Facebook login

## 10 Terraform: Upgrade AWS provider to 6.x (dependabot PR #946) (M)

Dependabot PR #946 bumps the hashicorp/aws requirement in `terraform/versions.tf`
from `~> 5.13` to `~> 6.74`. Major provider upgrade that affects the live AWS setup.

- Check the v6 upgrade guide for resources we use (removed/renamed arguments)
- Run `tofu init -upgrade` and `tofu plan` locally (needs `AWS_PROFILE` and local tfvars)
- Only merge #946 (or commit the bump) once the plan shows no unexpected replacements

## 7 CI: Renew SONAR_TOKEN before it expires (S)

New personal SonarCloud token created 2026-11-26 (SonarCloud deletes expired tokens, CI then fails with 'Failed to query JRE metadata'). Set a reminder before expiry, or switch to a Scoped Organization Token if the SonarCloud plan supports it.
Renewal procedure: terraform/modules/secrets_read/README.md (Phase staging /provided -> targeted tofu apply -> synced to GitHub).

## 4 Angular UI: Replace unmaintained ngx-logger (S)

ngx-logger is stuck on 5.0.12 (no releases for years, peer only rxjs). Still works with Angular 22, but if it breaks: replace with a small own logging service (same API subset: debug/info/warn/error, LoggerTestingModule in specs).

## 3 Angular UI: Reduce initial bundle size (M)

Prod build: initial 3.9 MB vs. 2 MB budget warning (angular.json budgets). Candidates: lazy load map/mapbox-gl and other feature areas via routes, check vendor size.
area-display.component.scss is 13.6 kB vs. 6 kB budget (flag sprite).

## 2 Angular UI: Switch from M2 to Material 3 theme (M)

Theme still uses mat.m2-* (kept on purpose during the update to keep the old look) plus global MDC tweaks in angular/src/styles.scss (lists, cards, form fields, button rows, nav icons).
Optional: try M3 (mat.theme), then re-check which global tweaks are still needed.

## 1 Angular UI: Migrate to standalone components, inject() and OnPush (L)

Angular 22 pinned ChangeDetectionStrategy.Eager on 36 components (22 defaults to OnPush), app still uses NgModules (standalone: false) and constructor injection. Lint rules prefer-standalone, prefer-inject and prefer-on-push-component-change-detection are switched off in angular/eslint.config.js.
Angular migrations: ng generate @angular/core:standalone, @angular/core:inject. OnPush needs care (manual change detection, signals). Re-enable the lint rules afterwards and check all pages visually, esp. the map (mapbox worker, popups) and dialogs.

---

## DONE 5 Angular UI: Update or remove json-server mock (S)

angular/json-server db.json is outdated compared to the real API (places search etc. differ). yarn mock now runs json-server@0.17.4 via npx (v1 dropped --routes/--middlewares).
Alternative for local UI testing: real backend with 'APP_NOAUTH_USER_ID=<app_user id> make run-noauth' in kotlin/ (see kotlin/AGENTS.md). Decide: refresh mock data or remove mock + mock.sh.

## DONE 6 Docs: Fix broken xref to geodata.adoc (S)

Antora build error: docs/modules/ROOT/pages/model/index.adoc links to geodata.adoc#_geographical_hierarchy (target of xref not found). Page still builds.

## DONE 9 Repo: Clean up stale branches and old Node (S)

Remote branch feat/update-github-actions-node24 (closed PR #903): git push origin --delete feat/update-github-actions-node24
Local branch material-17 (superseded by #942), check other old local branches (git branch).
nvm uninstall 24.11.0 (default is now 24 -> 24.22.3).

## DONE 8 CI: Merge dependabot PR #917 (setup-node v7, setup-java v6) (S)

Still open after the dependabot cleanup on 2026-11-26, not superseded by #944. Touches angular.yml, docs.yml (setup-node) and kotlin.yml (setup-java), should merge without conflicts.
