-- CFX Settings
fx_version 'cerulean'
game 'gta5'

-- Resource Information
author 'Ewe Framework'
description 'Weather Synchronization'
url 'https://www.eweframework.dev'
version '0.0.1'

-- Manifest
shared_scripts {
    'shared/shared.lua'
}

client_scripts {
    'client/client.lua'
}

server_scripts {
    'config.lua',
    'server/timezone.js',
    'server/provider.lua',
    'server/main.lua',
    'server/buckets.lua'
}

dependency 'ewe-core'
