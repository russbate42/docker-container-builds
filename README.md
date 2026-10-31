# Docker Builds

## AI Containers
Build contianer with
```bash
docker build -f TumbleweedAIToolkit/Dockerfile -t ai-toolkit:tw
```
For OpenSUSE or
```bash
docker build -f ./UbuntuAIToolkit/Dockerfile -t ai-toolkit:ub
```
For Ubuntu 24

To create a container with your username after `/home/`, use `--build-arg
USERNAME=<username>`

## LaTeX Containers
Build contianer with
```bash
docker build -f TumbleweedAIToolkit/Dockerfile -t tl2025:latest
```

