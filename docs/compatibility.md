# Compatibility and verification

Verified on 2027-01-01 using Blood 0.0.30 and official `firebirdsql/firebird` Docker images.
The library remains pure Blood; containers are used only for integration testing.

| Server image | Authentication | Protocol | Integration checks |
| --- | --- | --- | --- |
| `3.0.15` (amd64) | Srp, encrypted | 15 | 81 passed |
| `4.0.8` (amd64) | Srp256, encrypted | 17 | 97 passed |
| `5.0.5` (arm64) | Srp256, encrypted | 18 | 98 passed |

All servers kept their default authentication/encryption configuration. No legacy authentication
was enabled. Firebird 3's default authentication differs from 4/5; the caller selects `Auth.Srp`.
The driver prefers server-advertised ChaCha/ChaCha64; Firebird 3 supplies Arc4.

Checks include scalar parameter round-trips, NULLs across bitmap bytes, UTF-8 and binary data,
wide metadata, multi-batch results, BLOB writes/reads, session/transaction options, server errors,
INSERT/UPDATE/DELETE, affected counts, savepoints, rollback, singleton RETURNING, and Firebird 5
multi-row RETURNING. Firebird 4+ checks cover both INT128 extremes, NUMERIC(38,8), DECFLOAT including
special values, and time/timestamp with time zones, preserving those values as server-formatted text.

Thirty local regression tests cover the original 2.5 protocol and new packed rows, invalid BOOLEANs,
SRP proofs against a separately calculated server session, malformed SRP input, explicit plugin
selection, cipher vectors and fragmentation. The previous real 2.5.9 verification has not been
repeated in this change; its scripted regressions pass with `Auth.Legacy`.

Run `tests/integration.sh` to reproduce the matrix and incorrect-password rejection checks. Each
run creates a unique Compose project, uses generated credentials and localhost-only ephemeral
ports, and removes its containers and volumes on exit. Logs are retained in the printed temporary
directory. It does not connect to an existing application database.

## Boundaries

- Tested patch releases are listed above; the result is not a claim of testing every 3.x/4.x/5.x build.
- Modern negotiation offers protocols 13–18 and requires conditional acceptance (`op_cond_accept`).
- Firebird 5 uses protocol 18 even when the server can support 19; no inline BLOBs or scrollable cursors.
- New 4+ numeric and time-zone values use server conversion requested in BLR, not lossy client casts.
- `ReadConsistency = 1` on Firebird 4+ promotes both old READ COMMITTED variants. This is expected
  server behavior, not a lost TPB option. See the
  [configuration reference](https://firebirdsql.org/docs/html/en/refdocs/fbconf/firebird-configuration-reference.html).
- The driver and crypto implementation are experimental and unaudited; general-purpose BigInt
  exponentiation is variable-time. The tests establish interoperability, not cryptographic assurance.
- No support for wire compression, dual encryption keys, custom authentication/database encryption
  callbacks, arrays, events, services, statement reuse, or connection pooling was added.
