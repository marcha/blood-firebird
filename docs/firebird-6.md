# Firebird 6: research only

Checked 2027-01-01. No version 6 server was installed, no integration tests were run against it,
and the driver does not advertise or claim Firebird 6 support.

The official [roadmap](https://firebirdsql.org/en/roadmap/) (updated October 2026) still labels the
alpha milestone in progress. Its estimates are beta in Q2 2027 and final in Q4 2027; these are
plans, not released-version guarantees.

Changes relevant to a future driver update:

- SQL schemas are marked completed. Metadata identity can no longer be represented only by
  relation and field names: `Column` and metadata requests will need schema awareness. Existing
  catalog queries in the integration checker must also be reviewed against the new catalogs.
- The current [protocol header](https://github.com/FirebirdSQL/firebird/blob/master/src/remote/protocol.h)
  defines protocol 20 and prepare flags (`PROTOCOL_PREPARE_FLAG`). These would require explicit
  packet handling and tests before advertising protocol 20.
- Protocol 19 inline BLOB support already exists in Firebird 5.0.3 and is a separate potential
  improvement; it is not a feature unique to 6.
- The roadmap lists tablespaces and shared metadata caching as completed, with JSON functions
  and ROW types in review. Storage features do not by themselves establish wire compatibility;
  any new exposed data type needs a defined metadata mapping and codec/conversion behavior.

Next step when a suitable 6.0 release is available: add a separate experimental matrix entry,
review the released protocol and schema metadata, test identical relation names in different
schemas, then add only the required packets and value mappings. Keep 6 outside the supported
matrix until those checks pass.
