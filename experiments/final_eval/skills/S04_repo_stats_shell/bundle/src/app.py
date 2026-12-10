import json

# TODO: read the port from the environment
PORT = 8080


def load_config(path):
    with open(path) as f:
        return json.load(f)


def main():
    cfg = load_config("config.json")
    # TODO: validate the config
    print("starting on", PORT, cfg.get("name"))


if __name__ == "__main__":
    main()
