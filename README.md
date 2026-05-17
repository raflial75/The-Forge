# IT Command Generator

A desktop app to generate deployment commands from templates — just fill in the parameters and copy the result.

---

## Requirements

- [Node.js](https://nodejs.org/) (v18 or newer recommended)

---

## How to Run

Open a terminal in this folder and run:

```bash
npm install
npm start
```

The app will launch as a desktop window.

---

## How to Use

1. **Pick a template** from the left sidebar (Docker, Kubernetes, Nutanix, etc.)
2. **Fill in the parameters** — input fields are auto-generated from `{{param_name}}` placeholders
3. **Click "Copy Command"** — the full command is copied to clipboard

### Adding Your Own Commands

1. Click **+ New** in the sidebar
2. Enter a name, category, and your command using `{{param_name}}` for variables
   - Example: `kubectl apply -f {{manifest_file}} --namespace {{namespace}}`
3. Click **Save Template**

Your templates are saved automatically and persist between sessions.

---

## Project Structure

```
.
├── main.js       # Electron main process
├── preload.js    # Secure context bridge
├── index.html    # App UI (HTML + CSS + JS)
├── package.json  # Project config
└── README.md
```
