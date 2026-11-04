# Docker Builds

## AI Containers
Build contianer with
```bash
docker build -f TumbleweedAIToolkit/Dockerfile -t ai-toolkit:tw .
```
For OpenSUSE or
```bash
docker build -f UbuntuAIToolkit/Dockerfile -t ai-toolkit:ub .
```
For Ubuntu 24

To create a container with your username after `/home/`, use `--build-arg
USERNAME=<username>`

### Running
`./run_container.sh <image>`

To pass the container aware prompt name, override the variable DOCKER_CONTAINER
with whatever you want by passing `-e DOCKER_CONTAINER=<name>`.

See `--help`.

## LaTeX Containers
Build contianer with
```bash
docker build -f TumbleweedAIToolkit/Dockerfile -t tl2025:latest .
```
