# firebird

A Firebird 2.5 client for [Blood](https://github.com/anomalyco/blood), written in pure Blood: no
C code and no `fbclient` library.

> [!WARNING]
> **Not for production.** Blood is an early pre-alpha language, and this package is new.
> Reading, transactions and errors were checked against one live server, Firebird 2.5.9, with
> [`live_check`](#checking-against-your-server). Statements that change data and sending BLOBs were
> tested only against a simulated server.
>
> Firebird 2.5 has no encrypted login or traffic: the password and all data cross the network in
> plain text. Use it on a network you trust, or through a tunnel.

Developed with Blood 0.0.26.

## Install

There is no release tag yet, so pin a commit:

```sh
blood pkg add github:marcha/blood-firebird@FULL_COMMIT_SHA --name firebird --caps .Clock,.Net
```

## Use

```blood
fn raise_salaries(password: str) -> u64 needs { std.sys.Net, std.sys.Dns, std.sys.Poll, std.sys.Clock } fails { firebird.Error } {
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
  that number. `EXECUTE PROCEDURE` and `RETURNING` give one row.
- Outside of `Conn.tx`, every statement runs in its own transaction, which is committed when the
  statement succeeds and rolled back when it fails.
- `Config.tx` and `Conn.tx_with` set isolation, read-only mode, and what to do about locks.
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
| `NUMERIC`, `DECIMAL` with a scale | `Decimal` |
| `FLOAT`, `DOUBLE PRECISION` | `Double` |
| `CHAR`, `VARCHAR` | `Text`; trailing blanks of `CHAR` are removed |
| `CHAR`, `VARCHAR` with charset `OCTETS` | `Bytes` |
| `DATE`, `TIME`, `TIMESTAMP` | `Date`, `Time`, `Timestamp` |
| `BLOB SUB_TYPE TEXT` | `Text` |
| other `BLOB` | `Bytes` |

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

- Encrypted connections and the logins of Firebird 3 and later (SRP). Those servers accept this
  driver only with legacy authentication on and wire encryption not required, which is untested.
- Events, the services API, and creating databases.
- Reusing prepared statements, reading rows one at a time, connection pools, and an adapter for
  Blood's `sql` package.
- `ARRAY` columns, SQL dialect 1, and connection charsets other than UTF-8.

## Checking against your server

`live_check` compares values of every type, large and wide results, transaction options, and errors
with what the server itself reports. Its transactions are read-only, and it reads only system
tables.

```sh
export FIREBIRD_HOST=localhost FIREBIRD_DATABASE=employee FIREBIRD_USER=SYSDBA
read -rs FIREBIRD_PASSWORD && export FIREBIRD_PASSWORD
blood run live_check.main
```

`blood run live_check.main -- blobs` also sends BLOB parameters. The server may store those in the
database file until the transaction ends.

## Development

```sh
blood check && blood lint && blood test
```

The tests are in `conn_tests.blood` and `stmt_tests.blood`. They play scripted server answers
over Blood's simulated network and compare the bytes the driver sends.

## Credits

The structure follows Blood's own [`pg`](https://github.com/anomalyco/blood/tree/dev/pkg/pg)
package. The Go driver [`nakagami/firebirdsql`](https://github.com/nakagami/firebirdsql) was the
reference for the wire protocol. Both are under the MIT license; see [LICENSE](LICENSE).
