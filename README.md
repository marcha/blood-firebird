# firebird

A Firebird **2.5, 3, 4 and 5** client for [Blood](https://github.com/anomalyco/blood), written in
pure Blood: no C code and no `fbclient` library.

> [!WARNING]
> **Not for production.** Blood and this driver are experimental. The SRP adapter, wire ciphers,
> and Blood crypto primitives have not been audited. SRP currently uses general-purpose,
> variable-time `std.bigint` arithmetic; this is not a hardened constant-time implementation.
> Firebird 2.5 legacy login sends the password and traffic in plain text.

Developed and tested with Blood **0.0.30**. See [compatibility and test results](docs/compatibility.md).

## Install

```sh
blood pkg add github:marcha/blood-firebird@v0.2.0 --name firebird --caps .Clock,.Net,.Random
```

See the [0.2.0 release notes](CHANGELOG.md) for changes and migration requirements.

## Authentication and compatibility

| Server | `Config.auth` | Wire encryption | Tested protocol |
| --- | --- | --- | --- |
| 2.5 | `.Legacy` (explicit) | none | 10–12; regression tests |
| 3 | `.Srp` for stock 3.x configuration; `.Srp256` if enabled on server | Arc4 | 15 on 3.0.15 |
| 4 | `.Srp256` (default) | ChaCha64/ChaCha preferred | 17 on 4.0.8 |
| 5 | `.Srp256` (default) | ChaCha64/ChaCha preferred | 18 on 5.0.5 |
| 6 | not supported or tested | research only | [development notes](docs/firebird-6.md) |

Modern logins **require encryption** and offer only the selected authentication plugin. They never
fall back to legacy login or another plugin. `Srp256` exists since Firebird 3.0.4, but a stock 3.x
server may still enable only `Srp`. Select `.Srp` explicitly for that configuration.
`Conn.is_encrypted()` reports whether wire encryption was established.

Migration from the old driver: set `auth: .Legacy` for Firebird 2.5, and add `std.sys.Random` to
functions that call `connect` (plus `.Random` to package capabilities and dependency grants).

## Use

```blood
fn raise_salaries(password: str) -> u64 needs { std.sys.Net, std.sys.Dns, std.sys.Poll, std.sys.Clock, std.sys.Random } fails { firebird.Error } {
    let conn = firebird.connect(firebird.Config {
        host: "localhost",
        database: "employee",
        password: password.clone(),
    })?
    defer conn.close()

    let res = conn.query("SELECT FULL_NAME, SALARY FROM EMPLOYEE WHERE DEPT_NO = ?", [.Text("600")])?
    for row in res.rows {
        let name: Option<str> = row.text(0)?
        let salary: Option<decimal.Decimal> = row.decimal(1)?
    }

    // Commits when the block returns, rolls back when it fails.
    conn.tx() { t =>
        t.execute("UPDATE EMPLOYEE SET SALARY = SALARY * 1.1 WHERE DEPT_NO = ?", [.Text("600")])?
    }?
}
```

- `Conn.query` returns columns, rows, and the number of changed rows. `Conn.execute` returns only
  that number. `EXECUTE PROCEDURE` returns one row; Firebird 5 DML `RETURNING` can return multiple rows.
- Outside of `Conn.tx`, every statement runs in its own transaction, which is committed when the
  statement succeeds and rolled back when it fails.
- `Config.tx` and `Conn.tx_with` set isolation, read-only mode, and lock handling. Firebird 4+
  may promote both READ COMMITTED variants to READ CONSISTENCY, according to server configuration.
- `Error.Server` holds the server's error codes, with helpers such as `is_unique`,
  `is_foreign_key` and `is_lock_conflict`. Firebird 2.5 sends an SQL code only for errors found
  while preparing a statement, and no SQLSTATE.
- After a network or protocol failure or a timeout, `Conn.is_closed` is true and the connection
  cannot be used again.

[`examples/query`](examples/query/main.blood) is a complete program.

## Types

| Firebird | `Value` |
| --- | --- |
| `SMALLINT`, `INTEGER`, `BIGINT` | `Int` |
| `NUMERIC`, `DECIMAL` backed by 16/32/64-bit integers, with a scale | `Decimal` |
| `BOOLEAN` (3+) | `Bool`; accessor `Row.boolean` |
| `INT128`, 128-bit `NUMERIC`/`DECIMAL` (4+) | `Text` |
| `DECFLOAT(16)`, `DECFLOAT(34)` (4+) | `Text` |
| `TIME WITH TIME ZONE`, `TIMESTAMP WITH TIME ZONE` (4+) | `Text` |
| `FLOAT`, `DOUBLE PRECISION` | `Double` |
| `CHAR`, `VARCHAR` | `Text`; trailing blanks of `CHAR` are removed |
| `CHAR`, `VARCHAR` with charset `OCTETS` | `Bytes` |
| `DATE`, `TIME`, `TIMESTAMP` | `Date`, `Time`, `Timestamp` |
| `BLOB SUB_TYPE TEXT` | `Text` |
| other `BLOB` | `Bytes` |

- New 4+ types retain their native `Column.sql_type` (`Int128`, `DecFloat16`, `DecFloat34`,
  `TimeTz`, `TimestampTz`). The row BLR asks the server to format them as `VARCHAR(128)`;
  results are `Value.Text` without floating-point rounding or discarded time-zone information.
  Pass `Value.Text` to bind these types. Formatting is the server's canonical representation,
  not necessarily the spelling originally inserted. Native numeric/zone arithmetic is not exposed.
- The connection charset is always UTF-8, and the server converts from the charset of each column.
  Columns with charset `NONE` are not converted; when their content is not valid UTF-8, it arrives
  as `Bytes`.
- BLOB contents are loaded with the rows. With `load_blobs: false` you get `Value.Blob` addresses,
  to be read with `Conn.read_blob` inside the same `Conn.tx`.
- Every BLOB costs a few round trips of its own, so many rows with BLOBs are slow to load over a
  slow network. Leave the BLOB columns out of the query, or set `load_blobs: false`.
- `Text` and `Bytes` can be passed for a BLOB parameter. For other parameters they are limited to
  32765 bytes.

## Not supported

- Wire compression, database encryption key callbacks, custom authentication plugins, dual-key
  wire encryption, and older `op_accept_data` authentication flows. Modern login uses `op_cond_accept`.
- Protocol 19 inline BLOBs and protocol 18 scrollable cursors. Firebird 5 uses protocol 18 with
  forward-only fetching and the existing BLOB operations.
- Events, the services API, and creating databases.
- Reusing prepared statements, reading rows one at a time, connection pools, and an adapter for
  Blood's `sql` package.
- `ARRAY` columns, SQL dialect 1, and connection charsets other than UTF-8.

## Checking against your server

`live_check` compares values of every type, large and wide results, transaction options, and errors
with what the server itself reports. Its transactions are read-only, and it reads only system
tables. `FIREBIRD_PORT` defaults to 3050; `FIREBIRD_AUTH` defaults to `Srp256`
(and accepts `Srp` or `Legacy`).

```sh
export FIREBIRD_HOST=localhost FIREBIRD_DATABASE=employee FIREBIRD_USER=SYSDBA
read -rs FIREBIRD_PASSWORD && export FIREBIRD_PASSWORD
blood run live_check.main
```

`blood run live_check.main -- blobs` also sends BLOB parameters. The server may store those in the
database file until the transaction ends. `-- blobs writes` also creates `BLOOD_DRIVER_TEST`,
commits its creation, exercises DML/RETURNING/savepoints with rollback, then drops the table.
Use `writes` only on a disposable test database; interruption can leave the fixture table behind.

For a complete isolated matrix with automatic cleanup:

```sh
tests/integration.sh
```

This uses official pinned Docker images, random local ports and a generated test password. It checks
incorrect-password rejection too. Docker needs x86 emulation for the selected 3.x/4.x images on ARM.

## Development

```sh
blood check && blood lint && blood test
```

The tests are in `conn_tests.blood`, `stmt_tests.blood`, and `modern_tests.blood`. They play scripted server answers
over Blood's simulated network and compare the bytes the driver sends.

## Credits

The structure follows Blood's own [`pg`](https://github.com/anomalyco/blood/tree/dev/pkg/pg)
package. The Go driver [`nakagami/firebirdsql`](https://github.com/nakagami/firebirdsql) was the
reference for the wire protocol. Both are under the MIT license; see [LICENSE](LICENSE).

The modern protocol adapter was implemented against the official
[wire protocol documentation](https://firebirdsql.org/file/documentation/html/en/firebirddocs/wireprotocol/firebird-wire-protocol.html)
and Firebird's [SRP protocol implementation](https://github.com/FirebirdSQL/firebird/tree/v5.0.3/src/auth/SecureRemotePassword)
and [ChaCha plugin](https://github.com/FirebirdSQL/firebird/blob/v5.0.3/src/plugins/crypt/chacha/ChaCha.cpp).
