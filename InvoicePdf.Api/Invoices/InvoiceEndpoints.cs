using System.Diagnostics;

namespace InvoicePdf.Api.Invoices;

public static class InvoiceEndpoints
{
    public static IEndpointRouteBuilder MapInvoiceEndpoints(this IEndpointRouteBuilder app)
    {
        var invoices = app.MapGroup("/invoices").WithTags("Invoices");

        invoices.MapGet("/{number}/pdf", async (
            string number,
            InvoicePdfRenderer renderer,
            HttpContext context,
            CancellationToken cancellationToken) =>
        {
            var invoice = InvoiceStore.GetSample(number);

            var stopwatch = Stopwatch.StartNew();
            var pdf = await renderer.RenderAsync(invoice, cancellationToken);
            stopwatch.Stop();

            // Render time only, without network or serialization. The benchmark script reads it.
            context.Response.Headers["X-Render-Ms"] = stopwatch.ElapsedMilliseconds.ToString();

            return Results.File(pdf, "application/pdf", $"{invoice.Number}.pdf");
        })
        .WithName("GetInvoicePdf")
        .WithSummary("Renders an invoice to PDF.")
        .Produces(StatusCodes.Status200OK, contentType: "application/pdf");

        return app;
    }
}
