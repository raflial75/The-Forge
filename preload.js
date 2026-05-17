const { contextBridge, ipcRenderer } = require('electron');

contextBridge.exposeInMainWorld('electronAPI', {
  // ── Command Generator ──────────────────────────────────────────────────
  loadTemplates:    ()        => ipcRenderer.invoke('load-templates'),
  saveTemplates:    (t)       => ipcRenderer.invoke('save-templates', t),
  loadPlaybooks:    ()        => ipcRenderer.invoke('load-playbooks'),
  savePlaybooks:    (p)       => ipcRenderer.invoke('save-playbooks', p),
  copyToClipboard:  (text)    => ipcRenderer.invoke('copy-to-clipboard', text),

  // ── Connections & Settings ─────────────────────────────────────────────
  loadConnections:  ()        => ipcRenderer.invoke('load-connections'),
  saveConnections:  (c)       => ipcRenderer.invoke('save-connections', c),
  loadSettings:     ()        => ipcRenderer.invoke('load-settings'),
  saveSettings:     (s)       => ipcRenderer.invoke('save-settings', s),

  // ── File / Dir ─────────────────────────────────────────────────────────
  selectDirectory:  ()        => ipcRenderer.invoke('select-directory'),
  readFile:         (p)       => ipcRenderer.invoke('read-file', p),
  listDir:          (p)       => ipcRenderer.invoke('list-dir', p),

  // ── SSH ────────────────────────────────────────────────────────────────
  sshConnect:       (config)   => ipcRenderer.invoke('ssh-connect', config),
  sshExecute:       (sid, cmd) => ipcRenderer.invoke('ssh-execute', { sessionId: sid, command: cmd }),
  sshSendInput:     (sid, data)=> ipcRenderer.invoke('ssh-send-input', { sessionId: sid, data }),
  sshInterrupt:     (sid)      => ipcRenderer.invoke('ssh-interrupt', { sessionId: sid }),
  sftpUploadContent:(sid, content, remotePath) =>
                                ipcRenderer.invoke('sftp-upload-content', { sessionId: sid, content, remotePath }),
  sshDisconnect:    (sid)      => ipcRenderer.invoke('ssh-disconnect', { sessionId: sid }),

  // SSH output streaming
  onSshOutput:  (cb) => ipcRenderer.on('ssh-output', (_, d) => cb(d)),
  offSshOutput: ()   => ipcRenderer.removeAllListeners('ssh-output'),
});
