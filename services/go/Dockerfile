FROM golang:1.26-alpine@sha256:4d2cf55d41880773be5cf6ad35fbdd53d3555d44e476a7892594482eac973bbe AS build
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
