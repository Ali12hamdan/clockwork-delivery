FROM golang:1.27-alpine@sha256:8a75a689dd0c842764e6df05ff6d8a06fd2c2824f3668352f747bef28e6b39fa AS build
WORKDIR /src
COPY go/go.mod go/go.sum ./
RUN go mod download
COPY go/main.go go/tracing.go go/index.html ./
RUN CGO_ENABLED=0 go build -trimpath -ldflags="-s -w" -o /clock .

FROM scratch
WORKDIR /app/go
COPY --from=build /clock /clock
COPY web/ /app/web/
USER 10001:10001
EXPOSE 8080
HEALTHCHECK --interval=10s --timeout=3s CMD ["/clock", "healthcheck"]
ENTRYPOINT ["/clock"]
