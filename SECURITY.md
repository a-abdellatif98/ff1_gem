# Security policy

## Supported versions

| Version | Supported |
| --- | --- |
| 2.x | Yes |
| 1.x | No. 1.x did not implement FF1 correctly. Upgrade and re-encrypt, see the README. |

## Reporting a vulnerability

Please do not open a public issue for a security problem.

Report it privately through [GitHub's private vulnerability reporting](https://github.com/a-abdellatif98/ff1_gem/security/advisories/new). Include the ff1 version, Ruby version, and a minimal way to reproduce it.

You can expect a first reply within 7 days. Once a fix is ready, it ships in a patch release with a GitHub security advisory, and you are credited unless you ask not to be.

## Scope

In scope: wrong FF1 output, weaknesses in the one-way or text modes, key or plaintext leaks, and problems in the ActiveRecord integration.

Known limits that are documented and not treated as vulnerabilities:

- FF1 is deterministic: the same key, tweak and input always give the same output.
- Ciphertext is not authenticated, so tampering is not detected.
- One-way mode is keyed pseudonymization, not anonymization, and different inputs can map to the same output.
