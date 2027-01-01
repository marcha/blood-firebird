# Changelog

## 0.2.0 — 2027-01-01

Adds experimental Firebird 3, 4 and 5 support while retaining the pure Blood implementation.

- SRP/Srp256 authentication with required wire encryption; ChaCha/ChaCha64 and Arc4 support.
- Protocols 13–18, packed NULL-aware rows, BOOLEAN values, and Firebird 5 multi-row RETURNING.
- Firebird 4+ INT128, DECFLOAT, and time-zone types retain native metadata and return as
  server-formatted text to preserve precision and time-zone information.
- Reproducible Docker integration matrix: 81 checks on 3.0.15, 97 on 4.0.8, and 98 on 5.0.5,
  plus incorrect-password rejection. Thirty local regression tests pass.
- Blood 0.0.30 and the matching decimal dependency.
- Firebird 6 development notes only; no support claimed.

### Migration from 0.1.0

- Authentication defaults to `Auth.Srp256`. Set `auth: .Legacy` explicitly for Firebird 2.5,
  or `auth: .Srp` for Firebird 3 servers configured with Srp.
- Callers of `connect` now need `std.sys.Random`. Add `.Random` to package capabilities
  and dependency grants as appropriate.
- Exhaustive matches over `Value` and `SqlType` must handle the new variants.

This remains an experimental, unaudited driver. See [compatibility](docs/compatibility.md)
for tested versions and limitations.
