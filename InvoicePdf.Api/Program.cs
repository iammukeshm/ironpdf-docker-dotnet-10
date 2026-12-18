using InvoicePdf.Api.Invoices;
using IronPdf;
using IronPdf.Engines.Chrome;
using IronPdf.GrpcLayer;
using Scalar.AspNetCore;

var builder = WebApplication.CreateBuilder(args);

builder.Services.AddOpenApi();
builder.Services.AddHealthChecks();

var ironPdf = builder.Configuration.GetSection("IronPdf");

// In a container the key comes from the IronPdf__LicenseKey environment variable.
// Never bake it into the image.
var licenseKey = ironPdf["LicenseKey"];
if (!string.IsNullOrWhiteSpace(licenseKey))
{
    License.LicenseKey = licenseKey;
}

var engineHost = ironPdf["EngineHost"];
if (!string.IsNullOrWhiteSpace(engineHost))
{
    // Rendering happens in the IronPdfEngine container. This process never starts Chrome.
    var connection = IronPdfConnectionConfiguration.Docker;
    connection.Host = engineHost;
    connection.Port = ironPdf.GetValue("EnginePort", 33350);
    Installation.ConnectToIronPdfHost(connection);
}
else
{
    // The Dockerfile installs every native dependency at build time, as root.
    // At runtime the app runs as the non-root 'app' user, which cannot run apt-get anyway.
    Installation.LinuxAndDockerDependenciesAutoConfig = false;

    // Containers have no GPU. Without this, Chrome tries Vulkan first and logs an ANGLE error.
    Installation.ChromeGpuMode = ChromeGpuModes.Disabled;
}

builder.Services.AddSingleton<InvoiceHtmlBuilder>();
builder.Services.AddSingleton<InvoicePdfRenderer>();

var app = builder.Build();

if (app.Environment.IsDevelopment())
{
    app.MapOpenApi();
    app.MapScalarApiReference();
}

app.MapHealthChecks("/health");
app.MapInvoiceEndpoints();

app.Run();
