# Module 6 Part 3 GitOps deployment

Rudra Patel | COMP-4001 | Yarrow-Mullein Bank Services

The app repository runs tests and publishes commit-tagged backend, transactions, student portfolio, and syncer images to GHCR. The workflow copies the Kubernetes manifests to the GitOps repository, pins those four images to the commit SHA, and attaches the resulting manifests to the Actions run. Argo CD watches the GitOps repository on main.

The syncer copies only the user ID and transaction history from the banking database into the separate reporting database. The reporting service uses the identity verified by NGINX and Flask to read that user's report.

The app needs the Actions secrets CR_PAT, GITOPS_PAT, and GITOPS_REPO. The GitOps repository needs an initial main branch. Argo CD needs read access to the GitOps repository. The ymb-part3 namespace needs a backend-secret with the secret-key key and a ghcr-creds image pull secret for these private images. Configure credential values directly in GitHub and Kubernetes.
