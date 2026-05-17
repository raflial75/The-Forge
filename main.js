const { app, BrowserWindow, ipcMain, clipboard, dialog } = require('electron');
const path = require('path');
const fs   = require('fs');

let mainWindow;

// ── SSH Sessions ─────────────────────────────────────────────────────────────
// Loaded lazily so the app still opens even if ssh2 isn't installed yet
let Client;
const sshSessions = new Map();

function getSSHClient() {
  if (!Client) Client = require('ssh2').Client;
  return Client;
}

// ── Helpers ──────────────────────────────────────────────────────────────────
function genId() {
  return Date.now().toString(36) + Math.random().toString(36).slice(2, 6);
}

function dataPath(filename) {
  return path.join(app.getPath('userData'), filename);
}

function loadJson(filename, fallback) {
  const p = dataPath(filename);
  if (!fs.existsSync(p)) return fallback;
  try { return JSON.parse(fs.readFileSync(p, 'utf8')); }
  catch { return fallback; }
}

function saveJson(filename, data) {
  fs.writeFileSync(dataPath(filename), JSON.stringify(data, null, 2));
}

// ── Window ────────────────────────────────────────────────────────────────────
function createWindow() {
  mainWindow = new BrowserWindow({
    width: 1320,
    height: 840,
    minWidth: 1024,
    minHeight: 660,
    webPreferences: {
      preload: path.join(__dirname, 'preload.js'),
      contextIsolation: true,
      nodeIntegration: false,
    },
    title: 'IT Command Generator',
    backgroundColor: '#0f172a',
    show: false,
  });
  mainWindow.loadFile('index.html');
  mainWindow.once('ready-to-show', () => mainWindow.show());
  mainWindow.setMenuBarVisibility(false);
}

// ── Default Templates ─────────────────────────────────────────────────────────
function defaultTemplates() {
  return [
    { id: 'd1',  name: 'Docker Run Container',       category: 'Docker',     description: 'Run a container with port mapping and restart policy',      template: 'docker run -d --name {{container_name}} -p {{host_port}}:{{container_port}} --restart {{restart_policy}} {{image_name}}:{{tag}}' },
    { id: 'd2',  name: 'Docker Build Image',          category: 'Docker',     description: 'Build an image from a Dockerfile',                          template: 'docker build -t {{image_name}}:{{tag}} -f {{dockerfile_path}} {{build_context}}' },
    { id: 'd3',  name: 'Docker Compose Up',           category: 'Docker',     description: 'Start services from a compose file',                        template: 'docker-compose -f {{compose_file}} -p {{project_name}} up -d' },
    { id: 'd4',  name: 'kubectl Apply Manifest',      category: 'Kubernetes', description: 'Apply a manifest to the cluster',                           template: 'kubectl apply -f {{manifest_file}} --namespace {{namespace}} --context {{cluster_context}}' },
    { id: 'd5',  name: 'kubectl Scale Deployment',    category: 'Kubernetes', description: 'Scale a deployment to N replicas',                          template: 'kubectl scale deployment {{deployment_name}} --replicas={{replicas}} --namespace {{namespace}}' },
    { id: 'd6',  name: 'kubectl Rollout Restart',     category: 'Kubernetes', description: 'Rolling restart of a deployment',                           template: 'kubectl rollout restart deployment/{{deployment_name}} --namespace {{namespace}}' },
    { id: 'd7',  name: 'SCP Upload File',             category: 'Linux',      description: 'Copy a file to a remote server',                            template: 'scp -P {{ssh_port}} {{local_file}} {{username}}@{{remote_host}}:{{remote_path}}' },
    { id: 'd8',  name: 'SSH Connect',                 category: 'Linux',      description: 'SSH into a remote server',                                  template: 'ssh -i {{identity_file}} -p {{port}} {{username}}@{{remote_host}}' },
    { id: 'd9',  name: 'rsync Backup',                category: 'Linux',      description: 'Sync files from local to remote',                           template: 'rsync -avz --progress -e "ssh -p {{ssh_port}}" {{local_source}} {{username}}@{{remote_host}}:{{remote_dest}}' },
    { id: 'd10', name: 'acli VM Create',              category: 'Nutanix',    description: 'Create a VM using Nutanix acli',                            template: 'acli vm.create {{vm_name}} num_vcpus={{vcpus}} num_cores_per_vcpu={{cores}} memory={{memory_mb}}' },
    { id: 'd11', name: 'acli VM Disk Add',            category: 'Nutanix',    description: 'Add a disk to a Nutanix VM',                               template: 'acli vm.disk_create {{vm_name}} create_size={{disk_size_gb}}G container={{container_name}}' },
    { id: 'd12', name: 'ncli Container Create',       category: 'Nutanix',    description: 'Create a storage container',                               template: 'ncli container create name={{container_name}} sp-name={{storage_pool}}' },
    { id: 'd13', name: 'AWS EC2 Run Instance',        category: 'Cloud CLI',  description: 'Launch an EC2 instance',                                    template: 'aws ec2 run-instances --image-id {{ami_id}} --instance-type {{instance_type}} --key-name {{key_pair}} --subnet-id {{subnet_id}} --security-group-ids {{sg_id}} --region {{region}}' },
    { id: 'd14', name: 'Azure VM Create',             category: 'Cloud CLI',  description: 'Create an Azure Virtual Machine',                           template: 'az vm create --resource-group {{resource_group}} --name {{vm_name}} --image {{image}} --size {{vm_size}} --admin-username {{admin_user}} --location {{location}}' },
  ];
}

// ── IPC: Templates ────────────────────────────────────────────────────────────
ipcMain.handle('load-templates', async () => {
  const f = 'templates.json';
  if (!fs.existsSync(dataPath(f))) { const d = defaultTemplates(); saveJson(f, d); return d; }
  return loadJson(f, defaultTemplates());
});
ipcMain.handle('save-templates', async (_, t) => { saveJson('templates.json', t); return { success: true }; });

// ── IPC: Playbooks ─────────────────────────────────────────────────────────────
ipcMain.handle('load-playbooks', async () => loadJson('playbooks.json', []));
ipcMain.handle('save-playbooks', async (_, p) => { saveJson('playbooks.json', p); return { success: true }; });

// ── IPC: Clipboard ────────────────────────────────────────────────────────────
ipcMain.handle('copy-to-clipboard', async (_, text) => { clipboard.writeText(text); return true; });

// ── IPC: Connections ──────────────────────────────────────────────────────────
ipcMain.handle('load-connections', async () => loadJson('connections.json', []));
ipcMain.handle('save-connections', async (_, c) => { saveJson('connections.json', c); return { success: true }; });

// ── IPC: Settings ─────────────────────────────────────────────────────────────
const DEFAULT_SETTINGS = {
  scriptsPath: path.join(__dirname, 'scripts'),
  remoteScriptsPath: '/tmp/nkp-deploy',
};
ipcMain.handle('load-settings', async () => loadJson('settings.json', DEFAULT_SETTINGS));
ipcMain.handle('save-settings', async (_, s) => { saveJson('settings.json', s); return { success: true }; });

// ── IPC: File / Dir ───────────────────────────────────────────────────────────
ipcMain.handle('select-directory', async () => {
  const r = await dialog.showOpenDialog(mainWindow, { properties: ['openDirectory'], title: 'Select Scripts Directory' });
  return r.canceled ? null : r.filePaths[0];
});

ipcMain.handle('read-file', async (_, filePath) => {
  try { return { success: true, content: fs.readFileSync(filePath, 'utf8') }; }
  catch (e) { return { success: false, error: e.message }; }
});

ipcMain.handle('list-dir', async (_, dirPath) => {
  try { return { success: true, files: fs.readdirSync(dirPath) }; }
  catch (e) { return { success: false, error: e.message }; }
});

// ── IPC: SSH Connect ──────────────────────────────────────────────────────────
ipcMain.handle('ssh-connect', async (event, config) => {
  const SSHClient = getSSHClient();

  return new Promise((resolve) => {
    const sessionId = genId();

    function buildConnOpts(cfg, sock) {
      const opts = {
        host: cfg.host,
        port: parseInt(cfg.port) || 22,
        username: cfg.username,
        readyTimeout: 25000,
        keepaliveInterval: 10000,
      };
      if (sock) { opts.sock = sock; }
      if (cfg.authType === 'key' && cfg.privateKey) {
        try { opts.privateKey = fs.readFileSync(cfg.privateKey); }
        catch { opts.password = cfg.password; }
      } else {
        opts.password = cfg.password;
      }
      return opts;
    }

    function connectTarget(sock) {
      const conn = new SSHClient();
      const targetCfg = config.type === 'direct' ? config : config.target;

      conn.on('ready', () => {
        sshSessions.set(sessionId, { conn, jumpConn: sock ? sock._jumpConn : null });
        resolve({ success: true, sessionId });
      });
      conn.on('error', err => resolve({ success: false, error: 'Target: ' + err.message }));

      const opts = buildConnOpts(targetCfg, sock);
      conn.connect(opts);
    }

    if (config.type === 'direct') {
      connectTarget(null);
    } else {
      // Jump host tunnel
      const jumpConn = new SSHClient();
      jumpConn.on('ready', () => {
        const t = config.target;
        jumpConn.forwardOut('127.0.0.1', 0, t.host, parseInt(t.port) || 22, (err, stream) => {
          if (err) return resolve({ success: false, error: 'Tunnel: ' + err.message });
          stream._jumpConn = jumpConn;
          connectTarget(stream);
        });
      });
      jumpConn.on('error', err => resolve({ success: false, error: 'Jump host: ' + err.message }));
      jumpConn.connect(buildConnOpts(config.jump));
    }
  });
});

// ── IPC: SSH Execute (streams output back via IPC events) ─────────────────────
ipcMain.handle('ssh-execute', async (event, { sessionId, command }) => {
  return new Promise((resolve) => {
    const session = sshSessions.get(sessionId);
    if (!session) return resolve({ success: false, error: 'Session not found' });

    session.conn.exec(command, { pty: true }, (err, stream) => {
      if (err) return resolve({ success: false, error: err.message });

      session.activeStream = stream;

      stream.on('data', data => {
        event.sender.send('ssh-output', { sessionId, data: data.toString(), type: 'stdout' });
      });
      stream.stderr.on('data', data => {
        event.sender.send('ssh-output', { sessionId, data: data.toString(), type: 'stderr' });
      });
      stream.on('close', code => {
        session.activeStream = null;
        resolve({ success: true, exitCode: code });
      });
      stream.on('error', err => {
        session.activeStream = null;
        resolve({ success: false, error: err.message });
      });
    });
  });
});

// ── IPC: Send input to running process ───────────────────────────────────────
ipcMain.handle('ssh-send-input', async (_, { sessionId, data }) => {
  const session = sshSessions.get(sessionId);
  if (!session || !session.activeStream) return { success: false, error: 'No active process' };
  try {
    session.activeStream.write(data);
    return { success: true };
  } catch (e) { return { success: false, error: e.message }; }
});

// ── IPC: Send Ctrl+C to running process ──────────────────────────────────────
ipcMain.handle('ssh-interrupt', async (_, { sessionId }) => {
  const session = sshSessions.get(sessionId);
  if (!session || !session.activeStream) return { success: false, error: 'No active process' };
  try {
    session.activeStream.write('\x03');
    return { success: true };
  } catch (e) { return { success: false, error: e.message }; }
});

// ── IPC: SFTP Upload String Content ──────────────────────────────────────────
ipcMain.handle('sftp-upload-content', async (event, { sessionId, content, remotePath }) => {
  return new Promise((resolve) => {
    const session = sshSessions.get(sessionId);
    if (!session) return resolve({ success: false, error: 'Session not found' });

    session.conn.sftp((err, sftp) => {
      if (err) return resolve({ success: false, error: err.message });
      const ws = sftp.createWriteStream(remotePath);
      ws.on('close', () => resolve({ success: true }));
      ws.on('error', err => resolve({ success: false, error: err.message }));
      ws.end(Buffer.from(content, 'utf8'));
    });
  });
});

// ── IPC: SSH Disconnect ───────────────────────────────────────────────────────
ipcMain.handle('ssh-disconnect', async (_, { sessionId }) => {
  const session = sshSessions.get(sessionId);
  if (session) {
    try { session.conn.end(); } catch {}
    if (session.jumpConn) try { session.jumpConn.end(); } catch {}
    sshSessions.delete(sessionId);
  }
  return { success: true };
});

// ── App Lifecycle ─────────────────────────────────────────────────────────────
app.whenReady().then(createWindow);
app.on('window-all-closed', () => { if (process.platform !== 'darwin') app.quit(); });
app.on('activate', () => { if (BrowserWindow.getAllWindows().length === 0) createWindow(); });
