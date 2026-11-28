# ---------- build ----------
FROM mcr.hamdocker.ir/dotnet/sdk:10.0 AS build

ARG NUGET_SOURCE=https://repo.hmirror.ir/nuget

WORKDIR /src
COPY Directory.Build.props ServerMonitor.sln ./
COPY src/ServerMonitor.Domain/ServerMonitor.Domain.csproj src/ServerMonitor.Domain/
COPY src/ServerMonitor.Application/ServerMonitor.Application.csproj src/ServerMonitor.Application/
COPY src/ServerMonitor.Infrastructure/ServerMonitor.Infrastructure.csproj src/ServerMonitor.Infrastructure/
COPY src/ServerMonitor.Web/ServerMonitor.Web.csproj src/ServerMonitor.Web/

RUN dotnet restore src/ServerMonitor.Web/ServerMonitor.Web.csproj \
    --source "$NUGET_SOURCE"

COPY src/ src/
RUN dotnet publish src/ServerMonitor.Web/ServerMonitor.Web.csproj \
    -c Release -o /app/publish --no-restore /p:UseAppHost=false

# ---------- runtime ----------
FROM mcr.hamdocker.ir/dotnet/aspnet:10.0 AS runtime

ARG UBUNTU_MIRROR=https://repo.hmirror.ir/ubuntu

# iputils-ping is the ICMP fallback. curl is used by the health check.
RUN sed -i "s|^URIs: .*|URIs: ${UBUNTU_MIRROR}|" /etc/apt/sources.list.d/ubuntu.sources \
    && apt-get -o APT::Update::Error-Mode=any update \
    && apt-get install -y --no-install-recommends iputils-ping curl tzdata \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app
COPY --from=build --chown=root:root /app/publish .

# The app writes its Data Protection keys here.
RUN mkdir -p /app/keys && chown app:app /app/keys && chmod 700 /app/keys

USER app
ENV ASPNETCORE_URLS=http://+:8080 \
    ASPNETCORE_ENVIRONMENT=Production \
    DataProtection__KeysPath=/app/keys \
    Https__Redirect=false \
    DOTNET_gcServer=0 \
    DOTNET_CLI_TELEMETRY_OPTOUT=1

EXPOSE 8080
VOLUME ["/app/keys"]

HEALTHCHECK --interval=30s --timeout=5s --start-period=60s --retries=3 \
    CMD curl -fsS http://localhost:8080/healthz || exit 1

ENTRYPOINT ["dotnet", "ServerMonitor.Web.dll"]