program vpsbackup;


{ vpsbackup - written by Claude (an AI), reviewed by a human with a  compiler and no mercy.
  If it deletes your website, the AI did it. If it works, I did it. }


{ VPS Backup - browse a remote folder (default /var/www) over SSH,
  pick folders/files, and scp them to a local timestamped directory.

  Requires on the local machine: openssh-client (ssh + scp)
  Nothing extra is needed on the VPS. Only files readable by the SSH user
  can be copied (no sudo with scp).
  Authentication: SSH key (or ssh-agent). Password prompts are not supported.

  Build: Lazarus -> Project -> New Project from File... -> pick this file,
         then Run -> Build.   (or: lazbuild vpsbackup.lpi after Lazarus creates it) }

{$mode objfpc}{$H+}

uses
  Interfaces, // LCL widgetset
  Classes, SysUtils, Forms, Controls, StdCtrls, ExtCtrls, ComCtrls, Dialogs,
  Process, IniFiles;

type

  { TMainForm }

  TMainForm = class(TForm)
  private
    pnlTop, pnlBtns, pnlLeft, pnlLeftTop, pnlRight: TPanel;
    edHost, edPort, edUser, edKey, edRoot, edDest: TEdit;
    btnConnect, btnBrowseKey, btnBrowseDest, btnUp, btnAdd, btnRemove,
    btnBackup, btnCancel: TButton;
    lblPath: TLabel;
    lvRemote: TListView;
    lbSelected: TListBox;
    memoLog: TMemo;
    CurPath: string;
    Busy, Cancelled: Boolean;

    function MkLabel(AParent: TWinControl; const ACaption: string;
      ALeft, ATop: Integer): TLabel;
    function MkEdit(AParent: TWinControl; ALeft, ATop, AWidth: Integer;
      const AText: string): TEdit;
    function MkButton(AParent: TWinControl; const ACaption: string;
      ALeft, ATop, AWidth: Integer; AHandler: TNotifyEvent): TButton;
    procedure BuildUI;

    function IniPath: string;
    procedure LoadSettings;
    procedure SaveSettings;

    procedure Log(const S: string);
    procedure SetBusy(B: Boolean);
    function ExpandKey: string;
    function CheckConn: Boolean;
    procedure SshArgs(Args: TStrings);
    procedure ScpArgs(Args: TStrings);
    function RunCapture(const Exe: string; Args: TStrings;
      out Outp, Errp: string): Integer;
    procedure LoadDir(const APath: string);
    function JoinRemote(const ABase, AName: string): string;

    procedure ConnectClick(Sender: TObject);
    procedure UpClick(Sender: TObject);
    procedure RemoteDblClick(Sender: TObject);
    procedure AddClick(Sender: TObject);
    procedure RemoveClick(Sender: TObject);
    procedure BackupClick(Sender: TObject);
    procedure CancelClick(Sender: TObject);
    procedure BrowseKeyClick(Sender: TObject);
    procedure BrowseDestClick(Sender: TObject);
    procedure MainCloseQuery(Sender: TObject; var CanClose: Boolean);
  public
    constructor Create(TheOwner: TComponent); override;
  end;

{ ---------- helpers ---------- }

function ShellQuote(const S: string): string;
begin
  Result := '''' + StringReplace(S, '''', '''\''''', [rfReplaceAll]) + '''';
end;

{ ---------- TMainForm: construction ---------- }

constructor TMainForm.Create(TheOwner: TComponent);
begin
  inherited CreateNew(TheOwner); // no .lfm resource
  Caption := 'VPS Backup';
  Width := 1000;
  Height := 720;
  Position := poScreenCenter;
  OnCloseQuery := @MainCloseQuery;
  BuildUI;
  LoadSettings;
end;

function TMainForm.MkLabel(AParent: TWinControl; const ACaption: string;
  ALeft, ATop: Integer): TLabel;
begin
  Result := TLabel.Create(Self);
  Result.Parent := AParent;
  Result.Caption := ACaption;
  Result.Left := ALeft;
  Result.Top := ATop + 4;
end;

function TMainForm.MkEdit(AParent: TWinControl; ALeft, ATop, AWidth: Integer;
  const AText: string): TEdit;
begin
  Result := TEdit.Create(Self);
  Result.Parent := AParent;
  Result.SetBounds(ALeft, ATop, AWidth, 24);
  Result.Text := AText;
end;

function TMainForm.MkButton(AParent: TWinControl; const ACaption: string;
  ALeft, ATop, AWidth: Integer; AHandler: TNotifyEvent): TButton;
begin
  Result := TButton.Create(Self);
  Result.Parent := AParent;
  Result.SetBounds(ALeft, ATop, AWidth, 26);
  Result.Caption := ACaption;
  Result.OnClick := AHandler;
end;

procedure TMainForm.BuildUI;
begin
  { log at the very bottom (created first so it docks outermost) }
  memoLog := TMemo.Create(Self);
  memoLog.Parent := Self;
  memoLog.Align := alBottom;
  memoLog.Height := 170;
  memoLog.ReadOnly := True;
  memoLog.ScrollBars := ssAutoBoth;

  pnlBtns := TPanel.Create(Self);
  pnlBtns.Parent := Self;
  pnlBtns.Align := alBottom;
  pnlBtns.Height := 42;
  pnlBtns.BevelOuter := bvNone;
  btnBackup := MkButton(pnlBtns, 'Back up selection', 8, 8, 150, @BackupClick);
  btnCancel := MkButton(pnlBtns, 'Cancel', 168, 8, 90, @CancelClick);
  btnCancel.Enabled := False;

  { connection settings }
  pnlTop := TPanel.Create(Self);
  pnlTop.Parent := Self;
  pnlTop.Align := alTop;
  pnlTop.Height := 108;
  pnlTop.BevelOuter := bvNone;

  MkLabel(pnlTop, 'Host', 8, 8);
  edHost := MkEdit(pnlTop, 80, 8, 200, '');
  MkLabel(pnlTop, 'Port', 292, 8);
  edPort := MkEdit(pnlTop, 330, 8, 60, '22');
  MkLabel(pnlTop, 'User', 402, 8);
  edUser := MkEdit(pnlTop, 440, 8, 140, '');
  btnConnect := MkButton(pnlTop, 'Connect / List', 600, 7, 130, @ConnectClick);

  MkLabel(pnlTop, 'SSH key', 8, 40);
  edKey := MkEdit(pnlTop, 80, 40, 500, GetUserDir + '.ssh/id_ed25519');
  btnBrowseKey := MkButton(pnlTop, 'Browse...', 590, 39, 80, @BrowseKeyClick);
  MkLabel(pnlTop, 'Remote folder', 690, 40);
  edRoot := MkEdit(pnlTop, 780, 40, 190, '/var/www');

  MkLabel(pnlTop, 'Local dest', 8, 72);
  edDest := MkEdit(pnlTop, 80, 72, 500, GetUserDir + 'vps-backup');
  btnBrowseDest := MkButton(pnlTop, 'Browse...', 590, 71, 80, @BrowseDestClick);


  { left: remote browser }
  pnlLeft := TPanel.Create(Self);
  pnlLeft.Parent := Self;
  pnlLeft.Align := alLeft;
  pnlLeft.Width := 500;
  pnlLeft.BevelOuter := bvNone;

  pnlLeftTop := TPanel.Create(Self);
  pnlLeftTop.Parent := pnlLeft;
  pnlLeftTop.Align := alTop;
  pnlLeftTop.Height := 34;
  pnlLeftTop.BevelOuter := bvNone;
  btnUp := MkButton(pnlLeftTop, 'Up', 8, 4, 50, @UpClick);
  lblPath := MkLabel(pnlLeftTop, '(not connected)', 70, 4);

  btnAdd := TButton.Create(Self);
  btnAdd.Parent := pnlLeft;
  btnAdd.Align := alBottom;
  btnAdd.Height := 32;
  btnAdd.Caption := 'Add selected to backup list  >>  (nothing selected = current folder)';
  btnAdd.OnClick := @AddClick;

  lvRemote := TListView.Create(Self);
  lvRemote.Parent := pnlLeft;
  lvRemote.Align := alClient;
  lvRemote.ViewStyle := vsReport;
  lvRemote.MultiSelect := True;
  lvRemote.RowSelect := True;
  lvRemote.ReadOnly := True;
  with lvRemote.Columns.Add do begin Caption := 'Name'; Width := 340; end;
  with lvRemote.Columns.Add do begin Caption := 'Type'; Width := 80; end;
  lvRemote.OnDblClick := @RemoteDblClick;

  { right: backup list }
  pnlRight := TPanel.Create(Self);
  pnlRight.Parent := Self;
  pnlRight.Align := alClient;
  pnlRight.BevelOuter := bvNone;

  btnRemove := TButton.Create(Self);
  btnRemove.Parent := pnlRight;
  btnRemove.Align := alBottom;
  btnRemove.Height := 32;
  btnRemove.Caption := 'Remove selected from list';
  btnRemove.OnClick := @RemoveClick;

  lbSelected := TListBox.Create(Self);
  lbSelected.Parent := pnlRight;
  lbSelected.Align := alClient;
  lbSelected.MultiSelect := True;
end;

{ ---------- settings ---------- }

function TMainForm.IniPath: string;
begin
  Result := IncludeTrailingPathDelimiter(GetAppConfigDir(False)) + 'vpsbackup.ini';
end;

procedure TMainForm.LoadSettings;
var
  Ini: TIniFile;
begin
  if not FileExists(IniPath) then Exit;
  Ini := TIniFile.Create(IniPath);
  try
    edHost.Text := Ini.ReadString('conn', 'host', edHost.Text);
    edPort.Text := Ini.ReadString('conn', 'port', edPort.Text);
    edUser.Text := Ini.ReadString('conn', 'user', edUser.Text);
    edKey.Text := Ini.ReadString('conn', 'key', edKey.Text);
    edRoot.Text := Ini.ReadString('conn', 'root', edRoot.Text);
    edDest.Text := Ini.ReadString('backup', 'dest', edDest.Text);
  finally
    Ini.Free;
  end;
end;

procedure TMainForm.SaveSettings;
var
  Ini: TIniFile;
begin
  try
    ForceDirectories(ExtractFilePath(IniPath));
    Ini := TIniFile.Create(IniPath);
    try
      Ini.WriteString('conn', 'host', edHost.Text);
      Ini.WriteString('conn', 'port', edPort.Text);
      Ini.WriteString('conn', 'user', edUser.Text);
      Ini.WriteString('conn', 'key', edKey.Text);
      Ini.WriteString('conn', 'root', edRoot.Text);
      Ini.WriteString('backup', 'dest', edDest.Text);
    finally
      Ini.Free;
    end;
  except
    // settings are a convenience; ignore write errors
  end;
end;

{ ---------- misc ---------- }

procedure TMainForm.Log(const S: string);
begin
  memoLog.Lines.Add(S);
end;

procedure TMainForm.SetBusy(B: Boolean);
begin
  Busy := B;
  btnConnect.Enabled := not B;
  btnBackup.Enabled := not B;
  btnAdd.Enabled := not B;
  btnUp.Enabled := not B;
  if B then Screen.Cursor := crHourGlass else Screen.Cursor := crDefault;
end;

function TMainForm.ExpandKey: string;
begin
  Result := Trim(edKey.Text);
  if Copy(Result, 1, 2) = '~/' then
    Result := GetUserDir + Copy(Result, 3, MaxInt);
end;

function TMainForm.CheckConn: Boolean;
begin
  Result := (Trim(edHost.Text) <> '') and (Trim(edUser.Text) <> '');
  if not Result then
    ShowMessage('Please enter host and user first.');
end;

procedure TMainForm.SshArgs(Args: TStrings);
begin
  if ExpandKey <> '' then
  begin
    Args.Add('-i');
    Args.Add(ExpandKey);
  end;
  Args.Add('-p');
  Args.Add(Trim(edPort.Text));
  Args.Add('-o'); Args.Add('BatchMode=yes');
  Args.Add('-o'); Args.Add('StrictHostKeyChecking=accept-new');
  Args.Add('-o'); Args.Add('ConnectTimeout=10');
end;

function TMainForm.RunCapture(const Exe: string; Args: TStrings;
  out Outp, Errp: string): Integer;
var
  P: TProcess;
  Buf: array[0..4095] of Char;
  SO, SE, Chunk: string;
  N: LongInt;

  procedure Drain;
  begin
    while P.Output.NumBytesAvailable > 0 do
    begin
      N := P.Output.Read(Buf, SizeOf(Buf));
      if N <= 0 then Break;
      SetString(Chunk, PChar(@Buf[0]), N);
      SO := SO + Chunk;
    end;
    while P.Stderr.NumBytesAvailable > 0 do
    begin
      N := P.Stderr.Read(Buf, SizeOf(Buf));
      if N <= 0 then Break;
      SetString(Chunk, PChar(@Buf[0]), N);
      SE := SE + Chunk;
    end;
  end;

begin
  SO := '';
  SE := '';
  P := TProcess.Create(nil);
  try
    P.Executable := Exe;
    P.Parameters.Assign(Args);
    P.Options := [poUsePipes];
    P.Execute;
    while P.Running do
    begin
      Drain;
      if Cancelled then
      begin
        P.Terminate(1);
        Break;
      end;
      Application.ProcessMessages;
      Sleep(20);
    end;
    P.WaitOnExit;
    Drain;
    Result := P.ExitStatus;
  finally
    P.Free;
  end;
  Outp := SO;
  Errp := SE;
end;

function TMainForm.JoinRemote(const ABase, AName: string): string;
begin
  if ABase = '/' then Result := '/' + AName
  else Result := ABase + '/' + AName;
end;

{ ---------- remote browsing ---------- }

procedure TMainForm.LoadDir(const APath: string);
var
  Args: TStringList;
  Lines, Dirs, Files: TStringList;
  Outp, Errp, S: string;
  Code, i: Integer;
  It: TListItem;
  P: string;
begin
  if not CheckConn then Exit;
  P := Trim(APath);
  if P = '' then P := '/';
  while (Length(P) > 1) and (P[Length(P)] = '/') do
    Delete(P, Length(P), 1);

  Args := TStringList.Create;
  Lines := TStringList.Create;
  Dirs := TStringList.Create;
  Files := TStringList.Create;
  SetBusy(True);
  try
    SshArgs(Args);
    Args.Add(Trim(edUser.Text) + '@' + Trim(edHost.Text));
    Args.Add('ls -1ApL -- ' + ShellQuote(P));
    try
      Code := RunCapture('ssh', Args, Outp, Errp);
    except
      on E: Exception do
      begin
        Log('Could not run ssh: ' + E.Message);
        Exit;
      end;
    end;

    if (Code <> 0) and (Trim(Outp) = '') then
    begin
      Log('Listing failed (exit ' + IntToStr(Code) + '): ' + Trim(Errp));
      Exit;
    end;
    if (Code <> 0) and (Trim(Errp) <> '') then
      Log('Warning: ' + Trim(Errp));

    Lines.Text := Outp;
    for i := 0 to Lines.Count - 1 do
    begin
      S := Lines[i];
      if S = '' then Continue;
      if S[Length(S)] = '/' then
        Dirs.Add(Copy(S, 1, Length(S) - 1))
      else
        Files.Add(S);
    end;
    Dirs.Sort;
    Files.Sort;

    CurPath := P;
    lblPath.Caption := CurPath;
    lvRemote.Items.BeginUpdate;
    try
      lvRemote.Items.Clear;
      for i := 0 to Dirs.Count - 1 do
      begin
        It := lvRemote.Items.Add;
        It.Caption := Dirs[i];
        It.SubItems.Add('folder');
      end;
      for i := 0 to Files.Count - 1 do
      begin
        It := lvRemote.Items.Add;
        It.Caption := Files[i];
        It.SubItems.Add('file');
      end;
    finally
      lvRemote.Items.EndUpdate;
    end;
    Log('Listed ' + CurPath + ' (' + IntToStr(Dirs.Count) + ' folders, ' +
      IntToStr(Files.Count) + ' files)');
  finally
    SetBusy(False);
    Args.Free;
    Lines.Free;
    Dirs.Free;
    Files.Free;
  end;
end;

procedure TMainForm.ConnectClick(Sender: TObject);
begin
  SaveSettings;
  LoadDir(edRoot.Text);
end;

procedure TMainForm.UpClick(Sender: TObject);
var
  Root, P: string;
  k: Integer;
begin
  if CurPath = '' then Exit;
  Root := Trim(edRoot.Text);
  while (Length(Root) > 1) and (Root[Length(Root)] = '/') do
    Delete(Root, Length(Root), 1);
  if CurPath = Root then Exit; // don't climb above the configured root
  P := CurPath;
  k := Length(P);
  while (k > 0) and (P[k] <> '/') do Dec(k);
  if k <= 1 then P := '/' else P := Copy(P, 1, k - 1);
  LoadDir(P);
end;

procedure TMainForm.RemoteDblClick(Sender: TObject);
var
  It: TListItem;
begin
  It := lvRemote.Selected;
  if It = nil then Exit;
  if It.SubItems[0] = 'folder' then
    LoadDir(JoinRemote(CurPath, It.Caption));
end;

{ ---------- selection list ---------- }

procedure TMainForm.AddClick(Sender: TObject);
var
  i: Integer;
  Full: string;
  Any: Boolean;
begin
  if CurPath = '' then Exit;
  Any := False;
  for i := 0 to lvRemote.Items.Count - 1 do
    if lvRemote.Items[i].Selected then
    begin
      Any := True;
      Full := JoinRemote(CurPath, lvRemote.Items[i].Caption);
      if lbSelected.Items.IndexOf(Full) < 0 then
        lbSelected.Items.Add(Full);
    end;
  if not Any then
    if lbSelected.Items.IndexOf(CurPath) < 0 then
      lbSelected.Items.Add(CurPath);
end;

procedure TMainForm.RemoveClick(Sender: TObject);
var
  i: Integer;
begin
  for i := lbSelected.Items.Count - 1 downto 0 do
    if lbSelected.Selected[i] then
      lbSelected.Items.Delete(i);
end;

procedure TMainForm.BrowseKeyClick(Sender: TObject);
var
  D: TOpenDialog;
begin
  D := TOpenDialog.Create(Self);
  try
    D.InitialDir := GetUserDir + '.ssh';
    D.Title := 'Select SSH private key';
    if D.Execute then edKey.Text := D.FileName;
  finally
    D.Free;
  end;
end;

procedure TMainForm.BrowseDestClick(Sender: TObject);
var
  D: TSelectDirectoryDialog;
begin
  D := TSelectDirectoryDialog.Create(Self);
  try
    D.Title := 'Select local backup folder';
    if D.Execute then edDest.Text := D.FileName;
  finally
    D.Free;
  end;
end;

{ ---------- backup ---------- }

procedure TMainForm.ScpArgs(Args: TStrings);
begin
  Args.Add('-r');            // recurse into folders
  Args.Add('-p');            // keep times and modes
  Args.Add('-C');            // compress
  if ExpandKey <> '' then
  begin
    Args.Add('-i');
    Args.Add(ExpandKey);
  end;
  Args.Add('-P');            // scp uses capital P for the port
  Args.Add(Trim(edPort.Text));
  Args.Add('-o'); Args.Add('BatchMode=yes');
  Args.Add('-o'); Args.Add('StrictHostKeyChecking=accept-new');
  Args.Add('-o'); Args.Add('ConnectTimeout=10');
end;

procedure TMainForm.BackupClick(Sender: TObject);
var
  Dest, Stamp, Src, ParentDir, LocalDir, Outp, Errp: string;
  Args: TStringList;
  i, k, Code, Fails: Integer;
begin
  if not CheckConn then Exit;
  if lbSelected.Items.Count = 0 then
  begin
    ShowMessage('The backup list is empty. Select folders/files and click "Add".');
    Exit;
  end;
  if Trim(edDest.Text) = '' then
  begin
    ShowMessage('Please choose a local destination folder.');
    Exit;
  end;

  SaveSettings;
  Stamp := FormatDateTime('yyyy-mm-dd_hhnnss', Now);
  Dest := ExcludeTrailingPathDelimiter(Trim(edDest.Text)) + '/' + Stamp;
  if not ForceDirectories(Dest) then
  begin
    ShowMessage('Cannot create ' + Dest);
    Exit;
  end;

  Cancelled := False;
  Fails := 0;
  SetBusy(True);
  btnCancel.Enabled := True;
  Log('--- Backup started: ' + Dest);
  try
    for i := 0 to lbSelected.Items.Count - 1 do
    begin
      if Cancelled then Break;
      Src := lbSelected.Items[i];

      { keep the remote path structure: /var/www/site -> <dest>/var/www/ }
      k := Length(Src);
      while (k > 0) and (Src[k] <> '/') do Dec(k);
      if k <= 1 then ParentDir := '' else ParentDir := Copy(Src, 1, k - 1);
      LocalDir := Dest + ParentDir;
      if not ForceDirectories(LocalDir) then
      begin
        Log('Cannot create ' + LocalDir);
        Inc(Fails);
        Continue;
      end;

      Args := TStringList.Create;
      try
        ScpArgs(Args);
        Args.Add(Trim(edUser.Text) + '@' + Trim(edHost.Text) + ':' + Src);
        Args.Add(LocalDir + '/');
        Log('Copying ' + Src + ' ...');
        try
          Code := RunCapture('scp', Args, Outp, Errp);
        except
          on E: Exception do
          begin
            Log('Could not run scp: ' + E.Message);
            Inc(Fails);
            Break;
          end;
        end;
      finally
        Args.Free;
      end;

      if Trim(Outp) <> '' then Log(Trim(Outp));
      if Trim(Errp) <> '' then Log(Trim(Errp));
      if Cancelled then Break;
      if Code = 0 then
        Log('  done')
      else
      begin
        Log('  FAILED (scp exit ' + IntToStr(Code) + ')');
        Inc(Fails);
      end;
    end;

    if Cancelled then
      Log('--- Backup cancelled (partial data left in ' + Dest + ')')
    else if Fails = 0 then
    begin
      Log('--- Backup finished OK: ' + Dest);
      ShowMessage('Backup finished:' + LineEnding + Dest);
    end
    else
    begin
      Log('--- Finished with ' + IntToStr(Fails) + ' failed item(s). See log.');
      ShowMessage(IntToStr(Fails) + ' item(s) failed. See the log for details.');
    end;
  finally
    SetBusy(False);
    btnCancel.Enabled := False;
  end;
end;

procedure TMainForm.CancelClick(Sender: TObject);
begin
  Cancelled := True;
end;

procedure TMainForm.MainCloseQuery(Sender: TObject; var CanClose: Boolean);
begin
  if Busy then
  begin
    ShowMessage('An operation is running. Cancel it before closing.');
    CanClose := False;
  end
  else
    SaveSettings;
end;

var
  MainForm: TMainForm;

begin
  RequireDerivedFormResource := False;
  Application.Scaled := True;
  Application.Initialize;
  Application.CreateForm(TMainForm, MainForm);
  Application.Run;
end.
