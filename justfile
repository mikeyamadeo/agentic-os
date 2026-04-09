set dotenv-load := true

# List available commands
default:
    @just --list

# --- Library Commands ---

# Pull a skill or collection from the library
use name:
    claude --dangerously-skip-permissions --model opus "/aos-library use {{name}}"

# Add a new skill, agent, or prompt to the catalog
add prompt:
    claude --dangerously-skip-permissions --model opus "/aos-library add {{prompt}}"

# Push local changes back to the source
push name:
    claude --dangerously-skip-permissions --model opus "/aos-library push {{name}}"

# Remove a skill from the catalog
remove name:
    claude --dangerously-skip-permissions --model opus "/aos-library remove {{name}}"

# List all entries in the catalog with install status
list:
    claude --dangerously-skip-permissions --model opus "/aos-library list"

# Sync all installed items (re-pull from source)
sync:
    claude --dangerously-skip-permissions --model opus "/aos-library sync"

# Search the catalog by keyword
search keyword:
    claude --dangerously-skip-permissions --model opus "/aos-library search {{keyword}}"

# --- Workspace Commands ---

# Guided setup wizard (workspace + library components)
install:
    claude --dangerously-skip-permissions --model opus "/aos"

# Bootstrap workspace infrastructure
setup:
    claude --dangerously-skip-permissions --model opus "/aos workspace"
