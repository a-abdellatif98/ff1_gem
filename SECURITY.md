# Security policy

## Review status

No independent cryptographer or security firm has reviewed this gem, and its author is not a cryptographer. The README says [what is tested and what that does not prove](README.md#review-status).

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
- Ciphertext is not authenticated, so tampering is not detected. In format-preserving mode, a wrong key or tweak also gives a wrong value instead of an error.
- Short inputs have few possible values: six digits have only one million. Anyone who can have values encrypted under your key and tweak can build a full lookup table.
- One-way mode is keyed pseudonymization, not anonymization, and different inputs can map to the same output.
- One-way mode and text mode are this gem's own constructions around HMAC-SHA256 and FF1. Only the gem's own specs test them.
- The code is not written to run in constant time. It uses Ruby's big integers and string operations, so its timing may depend on the values it handles. Do not use it where an attacker can measure timing precisely.
- Keys stay in process memory while a cipher object exists and are not wiped afterwards. Generating, storing and rotating keys is up to your application.
