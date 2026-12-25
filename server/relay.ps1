# NextTimeline relay for Claude (MCP over stdio). Runs on the PowerShell built into Windows; installs nothing.
# It passes each tool call to the NextTimeline app on this PC (127.0.0.1 only) and returns the answer.
# The address and one-session token come from the file NextTimeline writes while "Allow external AI apps (MCP)" is on.
# When NextTimeline is closed, the tool list comes from tools.json so the tools are still visible to Claude.
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Web.Extensions
$utf8 = New-Object System.Text.UTF8Encoding($false)
$json = New-Object System.Web.Script.Serialization.JavaScriptSerializer
$json.MaxJsonLength = [int]::MaxValue
$json.RecursionLimit = 200
$reader = New-Object System.IO.StreamReader([Console]::OpenStandardInput(), $utf8)
$stdout = [Console]::OpenStandardOutput()
$protocols = @('2025-06-18', '2025-03-26', '2024-11-05')
$version = '0.1.0'
$offline = 'NextTimeline is not connected. Ask the user to open NextTimeline, open their project, then turn on AI Settings > External AI apps > "Allow external AI apps (MCP)" (Pro). It turns off each time NextTimeline closes. Then try again.'
$clientInfo = @{ name = 'Claude'; version = '0' }
$greeted = ''

function Send-Line([string]$text) {
  $bytes = $utf8.GetBytes(($text -replace '\r?\n', ' ') + "`n")
  $stdout.Write($bytes, 0, $bytes.Length)
  $stdout.Flush()
}
function Send-Result($id, $result) { Send-Line ($json.Serialize(@{ jsonrpc = '2.0'; id = $id; result = $result })) }
function Send-Error($id, [int]$code, [string]$message) { Send-Line ($json.Serialize(@{ jsonrpc = '2.0'; id = $id; error = @{ code = $code; message = $message } })) }
function Send-ToolError($id, [string]$message) {
  Send-Result $id @{ content = @(@{ type = 'text'; text = $message }); isError = $true }
}

# The newest session file: installer/portable app first folder, Microsoft Store app second.
function Get-Session {
  $files = @()
  if ($env:APPDATA) { $files += Join-Path $env:APPDATA 'NextTimeline\mcp-session.json' }
  if ($env:LOCALAPPDATA) { $files += Join-Path $env:LOCALAPPDATA 'Packages\NextTimeline.NextTimeline_*\LocalCache\Roaming\NextTimeline\mcp-session.json' }
  $found = @(Get-Item -Path $files -ErrorAction SilentlyContinue | Sort-Object LastWriteTimeUtc -Descending)
  foreach ($file in $found) {
    try {
      $s = $json.DeserializeObject([IO.File]::ReadAllText($file.FullName, $utf8))
      # The app that wrote the file must still be running, so a file left by a crash is never used.
      if ($s['port'] -and $s['token'] -and (Get-Process -Id $s['pid'] -ErrorAction SilentlyContinue)) { return $s }
    } catch { }
  }
  return $null
}

function Invoke-App($session, [string]$body, [int]$timeoutMs) {
  $req = [System.Net.HttpWebRequest]::Create("http://127.0.0.1:$([int]$session['port'])/mcp")
  $req.Method = 'POST'
  $req.Proxy = $null
  $req.AllowAutoRedirect = $false
  $req.ServicePoint.Expect100Continue = $false
  $req.ContentType = 'application/json'
  $req.Headers['Authorization'] = 'Bearer ' + $session['token']
  $req.Timeout = $timeoutMs
  $req.ReadWriteTimeout = $timeoutMs
  $bytes = $utf8.GetBytes($body)
  $req.ContentLength = $bytes.Length
  $out = $req.GetRequestStream()
  $out.Write($bytes, 0, $bytes.Length)
  $out.Close()
  $res = $req.GetResponse()
  try { return (New-Object System.IO.StreamReader($res.GetResponseStream(), $utf8)).ReadToEnd() } finally { $res.Close() }
}

# Tell the app who is calling, once per NextTimeline session, so its approval question names the right program.
function Send-Greeting($session) {
  if ($script:greeted -eq $session['token']) { return }
  $hello = @{ jsonrpc = '2.0'; id = 0; method = 'initialize'; params = @{ protocolVersion = $protocols[0]; capabilities = @{}; clientInfo = $clientInfo } }
  [void](Invoke-App $session ($json.Serialize($hello)) 10000)
  $script:greeted = $session['token']
}

$catalog = $json.DeserializeObject([IO.File]::ReadAllText((Join-Path $PSScriptRoot 'tools.json'), $utf8))
$labels = @{}
foreach ($tool in $catalog) { $labels[$tool['name']] = $tool }

# The running app's own list wins (it matches the installed version); titles and labels are added from tools.json.
function Get-Tools {
  $session = Get-Session
  if ($session) {
    try {
      $answer = $json.DeserializeObject((Invoke-App $session '{"jsonrpc":"2.0","id":1,"method":"tools/list"}' 8000))
      $tools = $answer['result']['tools']
      if ($tools.Count) {
        foreach ($tool in $tools) {
          $known = $labels[$tool['name']]
          if ($known) { $tool['title'] = $known['title']; $tool['annotations'] = $known['annotations'] }
          else {
            # A tool newer than this plugin: treat it as one that changes the project.
            $title = (Get-Culture).TextInfo.ToTitleCase(($tool['name'] -replace '_', ' '))
            $tool['title'] = $title
            $tool['annotations'] = @{ title = $title; readOnlyHint = $false; destructiveHint = $true }
          }
        }
        return , $tools
      }
    } catch { }
  }
  return , $catalog
}

while ($null -ne ($line = $reader.ReadLine())) {
  if (-not $line.Trim()) { continue }
  try { $msg = $json.DeserializeObject($line) } catch { Send-Error $null -32700 'Parse error.'; continue }
  if ($msg -isnot [System.Collections.IDictionary] -or -not $msg.ContainsKey('method')) {
    if ($msg -isnot [System.Collections.IDictionary]) { Send-Error $null -32600 'Invalid request.' }
    continue
  }
  if (-not $msg.ContainsKey('id')) { continue } # notifications need no answer
  $id = $msg['id']
  try {
    switch ($msg['method']) {
      'initialize' {
        $p = $msg['params']
        if ($p -and $p['clientInfo'] -and $p['clientInfo']['name']) { $clientInfo = $p['clientInfo'] }
        $v = $protocols[0]
        if ($p -and $protocols -contains $p['protocolVersion']) { $v = $p['protocolVersion'] }
        Send-Result $id @{
          protocolVersion = $v
          capabilities = @{ tools = @{ listChanged = $false } }
          serverInfo = @{ name = 'nexttimeline'; title = 'NextTimeline'; version = $version }
          instructions = 'Edits the video project open in NextTimeline on this PC. Call get_timeline first to see clips, captions and audio. The user approves access in NextTimeline once per session.'
        }
      }
      'ping' { Send-Result $id @{} }
      'tools/list' { Send-Result $id @{ tools = (Get-Tools) } }
      'tools/call' {
        $session = Get-Session
        if (-not $session) { Send-ToolError $id $offline; break }
        try { Send-Greeting $session } catch { Send-ToolError $id $offline; break }
        # From here the command may have run, so a lost answer must not be reported as "nothing happened".
        try { $answer = Invoke-App $session $line 660000 }
        catch { Send-ToolError $id 'NextTimeline stopped answering during this command, so it may or may not have been applied. Call get_timeline to check before trying again.'; break }
        Send-Line $answer
      }
      default { Send-Error $id -32601 ('Method not found: ' + $msg['method']) }
    }
  } catch { Send-Error $id -32603 $_.Exception.Message }
}
