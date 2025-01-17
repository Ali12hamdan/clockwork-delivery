# Reuse the exact executable and assets from the scratch release candidate.
FROM clockwork-go:local AS candidate
FROM gcr.io/distroless/static-debian12:nonroot@sha256:afa5c872c891853ca7fcf1f12c3edb23f7eeef36189728842dd51042ff57f7ab
WORKDIR /app/go
COPY --from=candidate /clock /clock
COPY --from=candidate /app/web /app/web
USER 10001:10001
EXPOSE 8080
HEALTHCHECK --interval=10s --timeout=3s CMD ["/clock", "healthcheck"]
ENTRYPOINT ["/clock"]
