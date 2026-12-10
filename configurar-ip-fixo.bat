@echo off
title Configurar IP Fixo - Sistema Facial

:: ============================================================
:: Descobre a versao do Windows
::   XP = 5.x | Vista/7/8 = 6.x | 10 e 11 = 10.x
:: ============================================================
set "MAJOR=0"
set "MINOR=0"
for /f "tokens=2 delims=[]" %%v in ('ver') do for /f "tokens=2" %%n in ("%%v") do for /f "tokens=1,2 delims=." %%x in ("%%n") do (
    set "MAJOR=%%x"
    set "MINOR=%%y"
)

:: Arquivo onde fica a mensagem real do netsh, para mostrar se der erro
set "LOG=%TEMP%\fixaip_netsh.log"

:: Numero maximo de IPs secundarios que o programa aceita
set "MAX_AUX=10"

:: MODERNO = Windows 10/11 -> cores, PowerShell e CHOICE
set "MODERNO=0"
if %MAJOR% GEQ 10 set "MODERNO=1"

:: validate=no so existe do Vista em diante (no XP da erro)
::   Vista (6.0) NAO aceita validate=no -> so a partir do 7 (6.1)
::   Sem validate=no o 7/8/10/11 testam o DNS e falham se ele nao responder.
set "VALIDA="
if %MAJOR% GEQ 7 set "VALIDA=validate=no"
if %MAJOR%==6 if %MINOR% GEQ 1 set "VALIDA=validate=no"

:: Cores so no 10/11. No XP as variaveis ficam vazias e o texto sai normal.
if "%MODERNO%"=="1" (
    for /F "tokens=1,2 delims=#" %%a in ('"prompt #$H#$E# & echo on & for %%b in (1) do rem"') do set "ESC=%%b"
)
setlocal EnableDelayedExpansion
if "%MODERNO%"=="1" (
    set "AM=!ESC![93m"
    set "VD=!ESC![92m"
    set "VM=!ESC![91m"
    set "CI=!ESC![96m"
    set "RS=!ESC![0m"
)

:: ============================================================
:: Precisa ser administrador (fsutil funciona do XP ao 11)
:: ============================================================
fsutil dirty query %SystemDrive% >nul 2>&1
if errorlevel 1 (
    call :cabecalho "ATENCAO"
    echo %VM%Este programa precisa ser executado como ADMINISTRADOR.%RS%
    echo.
    echo Como fazer:
    echo   1. Feche esta janela
    echo   2. Clique com o botao DIREITO no arquivo .bat
    if "%MODERNO%"=="1" (
        echo   3. Escolha "Executar como administrador"
    ) else (
        echo   3. Escolha "Executar como..." e use um usuario Administrador
    )
    echo.
    pause
    exit /b 1
)

:: ============================================================
:: PASSO 1 - Escolher a conexao
:: ============================================================
:passo1
call :cabecalho "PASSO 1 de 4 - Escolha a conexao de rede"
echo Estas sao as conexoes de rede deste computador:
echo.
set N=0
if "%MODERNO%"=="1" (
    call :listaModerno
) else (
    call :listaXP
)
if %N%==0 (
    echo %VM%Nenhuma conexao encontrada automaticamente.%RS%
    set "NOME_CONEXAO="
    set /p "NOME_CONEXAO=Digite o nome exato da conexao - ex: Ethernet: "
    if not defined NOME_CONEXAO goto passo1
    goto lerConfig
)
echo.
set "ESCOLHA="
set /p "ESCOLHA=Digite o NUMERO da conexao e aperte ENTER: "
if not defined ESCOLHA goto passo1
:: Remove espacos ao redor
for /f "tokens=* delims= " %%a in ("%ESCOLHA%") do set "ESCOLHA=%%a"
:: So aceita digitos (qualquer letra ou simbolo cai como invalido)
echo %ESCOLHA%| findstr /r "^[0-9][0-9]*$" >nul
if errorlevel 1 goto numeroInvalido
if not defined CON_%ESCOLHA% goto numeroInvalido
set "NOME_CONEXAO=!CON_%ESCOLHA%!"
goto lerConfig

:numeroInvalido
echo.
echo %VM%"%ESCOLHA%" nao e um numero valido da lista.%RS%
echo Digite apenas um dos numeros mostrados acima (ex: 1, 2, 3).
echo.
pause
goto passo1

:: Le o IP, mascara e gateway que a conexao esta usando agora
:lerConfig
set "IP_ATUAL="
set "MASC_ATUAL="
set "GW_ATUAL="
if "%MODERNO%"=="1" (
    call :configModerno
) else (
    call :configXP
)

:: ============================================================
:: PASSO 2 - IP fixo, mascara e gateway
:: ============================================================
:passo2
call :cabecalho "PASSO 2 de 4 - IP fixo deste computador"
echo Conexao escolhida: %CI%%NOME_CONEXAO%%RS%
if defined IP_ATUAL echo IP que ele esta usando agora: %CI%%IP_ATUAL%%RS%
echo.
set "IP_PRINCIPAL="
if defined IP_ATUAL (
    set /p "IP_PRINCIPAL=%AM%>%RS% Aperte ENTER para manter !IP_ATUAL! ou digite outro IP: "
) else (
    set /p "IP_PRINCIPAL=%AM%>%RS% Digite o IP fixo - ex: 192.168.0.50: "
)
if not defined IP_PRINCIPAL set "IP_PRINCIPAL=%IP_ATUAL%"
if not defined IP_PRINCIPAL (
    echo %VM%O IP e obrigatorio.%RS%
    pause
    goto passo2
)
call :validaIP "%IP_PRINCIPAL%"
if errorlevel 1 goto passo2

:: So testa se o IP esta em uso quando for diferente do atual
if "%IP_PRINCIPAL%"=="%IP_ATUAL%" goto mascara
echo Verificando se o IP %IP_PRINCIPAL% ja esta em uso na rede...
ping -n 1 -w 1000 %IP_PRINCIPAL% | findstr /i "TTL" >nul
if not errorlevel 1 (
    echo.
    echo %VM%O IP %IP_PRINCIPAL% ja esta sendo usado por outro aparelho.%RS%
    echo Escolha outro IP.
    pause
    goto passo2
)
echo %VD%OK, IP livre.%RS%

:mascara
echo.
set "PADRAO=255.255.255.0"
if defined MASC_ATUAL set "PADRAO=%MASC_ATUAL%"
set "MASCARA_PRINCIPAL="
set /p "MASCARA_PRINCIPAL=%AM%>%RS% Mascara [ENTER = %PADRAO%]: "
if not defined MASCARA_PRINCIPAL set "MASCARA_PRINCIPAL=%PADRAO%"
call :validaIP "%MASCARA_PRINCIPAL%"
if errorlevel 1 goto mascara

:gateway
echo.
echo O GATEWAY e o IP do roteador/modem da rede.
set "GATEWAY_PRINCIPAL="
if defined GW_ATUAL (
    set /p "GATEWAY_PRINCIPAL=%AM%>%RS% Gateway [ENTER = !GW_ATUAL!]: "
) else (
    set /p "GATEWAY_PRINCIPAL=%AM%>%RS% Digite o gateway - ex: 192.168.0.1: "
)
if not defined GATEWAY_PRINCIPAL set "GATEWAY_PRINCIPAL=%GW_ATUAL%"
if not defined GATEWAY_PRINCIPAL (
    echo %VM%O gateway e obrigatorio.%RS%
    goto gateway
)
call :validaIP "%GATEWAY_PRINCIPAL%"
if errorlevel 1 goto gateway

:: ============================================================
:: PASSO 3 - DNS
:: ============================================================
call :cabecalho "PASSO 3 de 4 - DNS"
echo %CI%Se nao souber o que colocar, apenas aperte ENTER nas duas perguntas.%RS%
echo.
set "DNS_PRIMARIO="
set /p "DNS_PRIMARIO=%AM%>%RS% DNS primario   [ENTER = 8.8.8.8]: "
if not defined DNS_PRIMARIO set "DNS_PRIMARIO=8.8.8.8"
set "DNS_SECUNDARIO="
set /p "DNS_SECUNDARIO=%AM%>%RS% DNS secundario [ENTER = 8.8.4.4]: "
if not defined DNS_SECUNDARIO set "DNS_SECUNDARIO=8.8.4.4"

:: ============================================================
:: PASSO 4 - IPs da catraca (aceita mais de um)
:: ============================================================
:passo4
set "NAUX=0"
call :cabecalho "PASSO 4 de 4 - IPs para comunicar com a catraca"
echo %CI%Se a catraca ja esta na mesma rede do computador, responda N.%RS%
echo Voce pode adicionar mais de um IP, um para cada rede de catraca.
echo.
call :perguntar "SN" "Adicionar IP da catraca? [S] Sim  [N] Nao: "
if /i "%RESP%"=="N" (
    set "OP=N"
    goto resumo
)
set "OP=S"

:addAux
set /a PROX=NAUX+1
call :cabecalho "PASSO 4 de 4 - IP da catraca numero %PROX%"
if %NAUX% GTR 0 (
    echo IPs ja adicionados:
    for /l %%i in (1,1,%NAUX%) do echo    %VD%!AUX_%%i!%RS% / !MASCAUX_%%i!
    echo.
)
set "TMP_IP="
if %NAUX%==0 (
    set /p "TMP_IP=%AM%>%RS% IP secundario [ENTER = 192.168.20.1]: "
) else (
    set /p "TMP_IP=%AM%>%RS% IP secundario numero %PROX% [ENTER = terminar]: "
)
if not defined TMP_IP (
    if %NAUX%==0 set "TMP_IP=192.168.20.1"
)
if not defined TMP_IP goto resumo
call :validaIP "%TMP_IP%"
if errorlevel 1 goto addAux

:: Nao pode repetir o IP principal
if "%TMP_IP%"=="%IP_PRINCIPAL%" (
    echo.
    echo %VM%Esse IP e o mesmo do IP fixo do computador.%RS%
    pause
    goto addAux
)

:: Nao pode repetir um IP secundario ja informado
set "DUP="
for /l %%i in (1,1,%NAUX%) do if "!AUX_%%i!"=="%TMP_IP%" set "DUP=1"
if defined DUP (
    echo.
    echo %VM%Esse IP ja foi adicionado na lista.%RS%
    pause
    goto addAux
)

:auxMascara
set "TMP_MASC="
set /p "TMP_MASC=%AM%>%RS% Mascara       [ENTER = 255.255.255.0]: "
if not defined TMP_MASC set "TMP_MASC=255.255.255.0"
call :validaIP "%TMP_MASC%"
if errorlevel 1 goto auxMascara

set /a NAUX+=1
set "AUX_%NAUX%=%TMP_IP%"
set "MASCAUX_%NAUX%=%TMP_MASC%"
echo.
echo %VD%Adicionado: %TMP_IP% / %TMP_MASC%%RS%

if %NAUX% GEQ %MAX_AUX% (
    echo.
    echo %AM%Limite de %MAX_AUX% IPs secundarios atingido.%RS%
    pause
    goto resumo
)
echo.
call :perguntar "SN" "Adicionar OUTRO IP para a catraca? [S] Sim  [N] Nao, continuar: "
if /i "%RESP%"=="S" goto addAux

:: ============================================================
:: RESUMO
:: ============================================================
:resumo
call :cabecalho "RESUMO - confira antes de aplicar"
echo    Conexao ............ %CI%%NOME_CONEXAO%%RS%
echo    IP fixo ............ %CI%%IP_PRINCIPAL%%RS%
echo    Mascara ............ %CI%%MASCARA_PRINCIPAL%%RS%
echo    Gateway ............ %CI%%GATEWAY_PRINCIPAL%%RS%
echo    DNS primario ....... %CI%%DNS_PRIMARIO%%RS%
echo    DNS secundario ..... %CI%%DNS_SECUNDARIO%%RS%
if "%NAUX%"=="0" set "OP=N"
if "%OP%"=="S" (
    echo    IPs da catraca ..... %CI%%NAUX% no total%RS%
    for /l %%i in (1,1,%NAUX%) do echo                         %CI%!AUX_%%i! / !MASCAUX_%%i!%RS%
) else (
    echo    IP da catraca ...... nao adicionar
)
echo.
call :perguntar "SNV" "Esta tudo certo? [S] Aplicar  [V] Voltar e corrigir  [N] Cancelar: "
if /i "%RESP%"=="V" goto passo2
if /i "%RESP%"=="N" (
    echo.
    echo Cancelado. Nada foi alterado.
    pause
    exit /b
)

:: ============================================================
:: APLICAR (sintaxe do netsh aceita do XP ao 11)
:: ============================================================
echo.
echo Aplicando configuracao, aguarde...
echo.

echo  - Definindo IP fixo, mascara e gateway...
netsh interface ip set address name="%NOME_CONEXAO%" source=static addr=%IP_PRINCIPAL% mask=%MASCARA_PRINCIPAL% gateway=%GATEWAY_PRINCIPAL% gwmetric=1 >"%LOG%" 2>&1
if errorlevel 1 (
    set "ERRO=Falha ao definir o IP fixo."
    goto endERROR
)

echo  - Definindo DNS primario...
netsh interface ip set dns name="%NOME_CONEXAO%" source=static addr=%DNS_PRIMARIO% register=primary %VALIDA% >"%LOG%" 2>&1
if errorlevel 1 (
    set "ERRO=Falha ao definir o DNS primario."
    goto endERROR
)

if "%DNS_SECUNDARIO%"=="%DNS_PRIMARIO%" goto pulaDns2
echo  - Definindo DNS secundario...
netsh interface ip add dns name="%NOME_CONEXAO%" addr=%DNS_SECUNDARIO% index=2 %VALIDA% >"%LOG%" 2>&1
if errorlevel 1 (
    set "ERRO=Falha ao definir o DNS secundario."
    goto endERROR
)


:pulaDns2
if "%OP%"=="N" goto verificar

set "IDX_AUX=0"
:proxAux
set /a IDX_AUX+=1
if %IDX_AUX% GTR %NAUX% goto verificar
set "A_IP=!AUX_%IDX_AUX%!"
set "A_MASC=!MASCAUX_%IDX_AUX%!"
echo  - Adicionando IP da catraca %A_IP% ...
netsh interface ip add address name="%NOME_CONEXAO%" addr=%A_IP% mask=%A_MASC% >"%LOG%" 2>&1
if errorlevel 1 (
    set "ERRO=Falha ao adicionar o IP da catraca %A_IP%."
    goto endERROR
)
goto proxAux

:: Confere se o IP realmente ficou na placa (algumas versoes do netsh
:: retornam sucesso mesmo quando nao aplicam)
:verificar
echo  - Conferindo se o IP foi aplicado...
ping -n 4 127.0.0.1 >nul
netsh interface ip show config name="%NOME_CONEXAO%" >"%LOG%" 2>&1
findstr /c:"%IP_PRINCIPAL%" "%LOG%" >nul
if errorlevel 1 (
    set "ERRO=O Windows nao manteve o IP %IP_PRINCIPAL% na conexao."
    goto endERROR
)

:endFim
if not "%MODERNO%"=="1" color 0A
echo.
echo %VD%============================================================%RS%
echo %VD%   PRONTO. Configuracao concluida com sucesso.%RS%
echo %VD%============================================================%RS%
echo.
pause
exit /b

:endERROR
if not "%MODERNO%"=="1" color 0C
echo.
echo %VM%ERRO: %ERRO%%RS%
echo.
if exist "%LOG%" (
    echo Mensagem do Windows:
    type "%LOG%"
    echo.
)
echo Para o computador nao ficar sem internet, a conexao foi
echo devolvida para o modo automatico - DHCP.
netsh interface ip set address name="%NOME_CONEXAO%" source=dhcp >nul
netsh interface ip set dns name="%NOME_CONEXAO%" source=dhcp >nul
echo %AM%DHCP ATIVADO%RS%
echo.
echo Confira os dados digitados e rode o programa de novo.
pause
exit /b

:: ============================================================
:: FUNCOES
:: ============================================================
:cabecalho
cls
echo %CI%============================================================%RS%
echo %CI%   CONFIGURAR IP FIXO - SISTEMA FACIAL%RS%
echo %CI%============================================================%RS%
echo.
echo %AM%%~1%RS%
echo.
exit /b

:: ---------- Lista de conexoes: Windows 10/11 (PowerShell) ----------
:listaModerno
for /f "tokens=1,* delims=|" %%a in ('powershell -NoProfile -Command "Get-NetAdapter | Sort-Object Name | ForEach-Object { $_.Name + '|' + $_.Status }"') do (
    set /a N+=1
    set "CON_!N!=%%a"
    if /i "%%b"=="Up" (
        echo    [!N!] %%a   - %VD%CONECTADA%RS%
    ) else (
        echo    [!N!] %%a   - %AM%sem conexao%RS%
    )
)
exit /b

:: ---------- Lista de conexoes: XP/7/8 (netsh) ----------
:listaXP
for /f tokens^=2^ delims^=^" %%a in ('netsh interface ip show config 2^>nul') do (
    set "NM=%%a"
    if /i not "!NM:~0,8!"=="Loopback" (
        set /a N+=1
        set "CON_!N!=%%a"
        echo    [!N!] %%a
    )
)
exit /b

:: ---------- IP/mascara/gateway atuais: Windows 10/11 ----------
:configModerno
for /f "delims=" %%a in ('powershell -NoProfile -Command "$a='%NOME_CONEXAO%'; $c=Get-NetIPConfiguration -InterfaceAlias $a -EA 0; $i=$c.IPv4Address | Select-Object -First 1; $g=$c.IPv4DefaultGateway | Select-Object -First 1; $tbl=@{32='255.255.255.255';31='255.255.255.254';30='255.255.255.252';29='255.255.255.248';28='255.255.255.240';27='255.255.255.224';26='255.255.255.192';25='255.255.255.128';24='255.255.255.0';23='255.255.254.0';22='255.255.252.0';21='255.255.248.0';20='255.255.240.0';19='255.255.224.0';18='255.255.192.0';17='255.255.128.0';16='255.255.0.0';15='255.254.0.0';14='255.252.0.0';13='255.248.0.0';12='255.240.0.0';11='255.224.0.0';10='255.192.0.0';9='255.128.0.0';8='255.0.0.0'}; if($i){ 'IP_ATUAL='+$i.IPAddress; $m=$tbl[[int]$i.PrefixLength]; if($m){ 'MASC_ATUAL='+$m } }; if($g){ 'GW_ATUAL='+$g.NextHop }"') do set "%%a"
exit /b

:: ---------- IP/mascara/gateway atuais: XP/7/8 (netsh) ----------
:configXP
for /f "tokens=1,* delims=:" %%a in ('netsh interface ip show config name^="%NOME_CONEXAO%" 2^>nul') do (
    call :guardaValor "%%a" "%%b"
)
exit /b

:guardaValor
set "ROT=%~1"
set "VAL=%~2"
if not defined VAL exit /b
set "VAL=%VAL:(= %"
set "VAL=%VAL:)= %"
for %%w in (%VAL%) do call :testaValor "%%w"
exit /b

:testaValor
echo %~1| findstr /r "^[0-9][0-9]*\.[0-9][0-9]*\.[0-9][0-9]*\.[0-9][0-9]*$" >nul
if errorlevel 1 exit /b
echo %ROT%| findstr /c:"ateway" >nul
if not errorlevel 1 (
    if not defined GW_ATUAL set "GW_ATUAL=%~1"
    exit /b
)
set "TMPV=%~1"
if "%TMPV:~0,4%"=="255." (
    if not defined MASC_ATUAL set "MASC_ATUAL=%~1"
    exit /b
)
echo %ROT%| findstr /c:"IP" >nul
if not errorlevel 1 (
    if not defined IP_ATUAL set "IP_ATUAL=%~1"
)
exit /b

:: ---------- Pergunta de uma letra ----------
:: Uso: call :perguntar "SNV" "mensagem"  -> resposta em RESP
:: 10/11 usa CHOICE (sem ENTER). XP nao tem CHOICE, entao usa SET /P.
:perguntar
set "RESP="
set "OPC=%~1"
if not "%MODERNO%"=="1" goto perguntarXP
choice /c %OPC% /n /m "%~2"
set /a IDX=%errorlevel%-1
set "RESP=!OPC:~%IDX%,1!"
exit /b
:perguntarXP
set "RESP="
set /p "RESP=%~2"
if not defined RESP goto perguntarXP
if not "%RESP:~1%"=="" goto perguntarXP
echo %OPC%| findstr /i /c:"%RESP%" >nul
if errorlevel 1 goto perguntarXP
exit /b

:validaIP
echo %~1| findstr /r "^[0-9][0-9]*\.[0-9][0-9]*\.[0-9][0-9]*\.[0-9][0-9]*$" >nul
if errorlevel 1 (
    echo.
    echo %VM%"%~1" nao e um endereco valido.%RS%
    echo Use somente numeros no formato 192.168.0.10 ^(quatro grupos separados por ponto^).
    echo.
    pause
    exit /b 1
)
exit /b 0
