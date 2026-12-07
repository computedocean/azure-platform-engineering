# Security policy

This repository holds infrastructure-as-code samples. It contains no secrets,
subscription IDs, tenant IDs or client IDs: CI authenticates to Azure with
OpenID Connect (OIDC) federated credentials, and identifiers are read from
GitHub repository **variables** at run time.

If you find something that looks like a credential or a security issue,
please open a private security advisory on this repository instead of a
public issue.
