# Certificates

`dexcom_cert1.pem` and `dexcom_cert1.der` contain the same public X.509
intermediate CA certificate (`CN=DEX03PG1`, issued by `CN=DEX00PG1`).
They do not contain a private key.

Detailed metadata about device or leaf certificates must not be committed to
this repository. Before any distributed feature relies on this certificate,
its origin, redistribution terms and authorized Dexcom use must be confirmed
through the official Dexcom partner process.
