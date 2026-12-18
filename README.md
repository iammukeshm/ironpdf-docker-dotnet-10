# IronPDF in Docker on .NET 10

Sample code for the article [IronPDF in Docker on .NET 10](https://codewithmukesh.com/blog/ironpdf-docker-dotnet-10/).

An ASP.NET Core (.NET 10) minimal API that renders a 46-line invoice to PDF with IronPDF 2026.12.1, packaged for Docker in several ways, all running as a non-root user.

## What is in here

| File | What it builds |
|---|---|
| `Dockerfile` | Ubuntu 24.04 (`aspnet:10.0`) + Chrome dependencies. The recommended setup. |
| `docker/Dockerfile.azurelinux` | Azure Linux 3.0 (`aspnet:10.0-azurelinux3.0`) + Chrome dependencies via tdnf. |
| `docker/Dockerfile.remote-engine` | Chiseled API (`aspnet:10.0-noble-chiseled-extra`) with `IronPdf.Slim`; rendering happens in IronPdfEngine. |
| `docker/Dockerfile.base` | Base image for `dotnet publish -t:PublishContainer`. |
| `docker/Dockerfile.no-deps` | Fails on purpose: no Chrome dependencies. |
| `docker/Dockerfile.alpine` | Fails on purpose: Alpine (musl). |
| `compose.yaml` | The local-Chrome API on :8080, and the chiseled API + IronPdfEngine on :8081. |
| `benchmarks/bench.sh` | Measures startup, first render, warm render and memory per image. |

## Run it

You need an IronPDF license key. A [free 30 day trial key](https://ironpdf.com/get-started/license-keys/#trial-license) works. Without a key, renders in a container throw `LicensingException`.

```bash
echo "IRONPDF_LICENSE_KEY=your-key" > .env
docker compose up --build
```

Then open:

- http://localhost:8080/invoices/INV-2026-0841/pdf (Chrome inside the API container)
- http://localhost:8081/invoices/INV-2026-0841/pdf (Chrome inside the IronPdfEngine container)

Locally (Windows/macOS), `dotnet run --project InvoicePdf.Api` uses the regular `IronPdf` package; set the key with `dotnet user-secrets set IronPdf:LicenseKey your-key --project InvoicePdf.Api`. Scalar is at `/scalar` in Development.

## SDK container publish

```bash
docker build -f docker/Dockerfile.base -t localhost:5000/ironpdf-base:10.0 .
docker push localhost:5000/ironpdf-base:10.0
dotnet publish InvoicePdf.Api -c Release -r linux-x64 -p:IronPdfPackage=IronPdf.Linux -t:PublishContainer -p:ContainerBaseImage=localhost:5000/ironpdf-base:10.0 -p:ContainerRepository=invoicepdf
```

The base image has to come from a registry (for local testing: `docker run -d -p 5000:5000 registry:3`).

## Benchmarks

```bash
docker build -t invoicepdf:noble .
docker build -f docker/Dockerfile.azurelinux -t invoicepdf:azurelinux .
docker build -f docker/Dockerfile.remote-engine -t invoicepdf:remote-chiseled-extra .
# plus invoicepdf:sdk-publish from the section above, with -p:ContainerImageTag=sdk-publish
IRONPDF_LICENSE_KEY=your-key ./benchmarks/bench.sh 5 10
```

Results are appended to `benchmarks/results.csv`.
