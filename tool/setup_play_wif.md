# Google Play auto-upload without JSON keys (WIF)

Use this when Organization Policy blocks
`iam.disableServiceAccountKeyCreation`.

Full steps (Arabic + commands): see **PUBLISHING.md → رفع تلقائي إلى Google Play**.

You will create:
1. A service account **with no keys**
2. Invite it in Play Console
3. A Workload Identity Pool + GitHub OIDC provider
4. Two GitHub **Variables** (not secrets):
   - `PLAY_WORKLOAD_IDENTITY_PROVIDER`
   - `PLAY_SERVICE_ACCOUNT`

Never paste credentials into chat.
