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
For Ubuntu 24. For Mac, Ubuntu will work but depends on the hardware. We may
need to update the Ubuntu build for Apple silicon, which would be Ubuntu built
on arm.

To create a container with your username after `/home/`, use `--build-arg
USERNAME=<username>`. One simply has to *be consistent* with the home directory.
The container will work either way, but inconsistent home directories will break
config files. If user `johndoe` wants to be logged in as `johndoe` in the
container, build it as such. Otherwise, user home will be `/home/dev`.
Correcting this at the shell script level is a work in progress. Current
recommendations are to build as your local username. 

### Running
`./run_container.sh -d <MountDir> <image>`
This automatically assumes there is a file `~/.config/agent-box/secrets.env`. If
it does not exist, create it from the example here.

To pass the container aware prompt name, override the variable DOCKER_CONTAINER
with whatever you want by passing `-e DOCKER_CONTAINER=<name>`.

See `--help`.

## LaTeX Containers
Build contianer with
```bash
docker build -f TumbleweedAIToolkit/Dockerfile -t tl2025:latest .
```
