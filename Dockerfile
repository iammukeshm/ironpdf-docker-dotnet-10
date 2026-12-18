# IronPDF on .NET 10, Ubuntu 24.04 (the default aspnet:10.0 image), running as non-root.

FROM mcr.microsoft.com/dotnet/sdk:10.0 AS build
WORKDIR /src
COPY global.json .
COPY InvoicePdf.Api/InvoicePdf.Api.csproj InvoicePdf.Api/
RUN dotnet restore InvoicePdf.Api/InvoicePdf.Api.csproj
COPY InvoicePdf.Api/ InvoicePdf.Api/
RUN dotnet publish InvoicePdf.Api/InvoicePdf.Api.csproj -c Release -r linux-x64 --self-contained false -o /app/publish

FROM mcr.microsoft.com/dotnet/aspnet:10.0 AS final

# Chrome's native dependencies, as listed by IronPDF for Ubuntu 24.04 (note the t64 names).
# Installed at build time, as root, so the app never needs apt-get at runtime.
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
       libasound2t64 libatk1.0-0t64 libatk-bridge2.0-0t64 libcairo2 libcups2t64 libdbus-1-3 \
       libdrm2 libexpat1 libfontconfig1 libgbm1 libglib2.0-0t64 libgtk-3-0t64 libnspr4 libnss3 \
       libpango-1.0-0 libpangocairo-1.0-0 libx11-6 libxcb1 libxcomposite1 libxdamage1 libxext6 \
       libxfixes3 libxkbcommon0 libxrandr2 fonts-liberation \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app
COPY --from=build /app/publish .

# NuGet unpacks package files with mode 744 and COPY leaves them owned by root, so the
# non-root user cannot execute IronCefSubprocess. Chrome then fails to start its helper processes and every render
# times out after 65 seconds.
RUN chmod 755 /app/IronCefSubprocess

# The built-in non-root user (UID 1654) from the .NET base image.
USER $APP_UID
ENTRYPOINT ["dotnet", "InvoicePdf.Api.dll"]
