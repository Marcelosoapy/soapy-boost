# =====================================================================
#  Soapy Boost — Configuração do produto
#  Mude aqui o repositório de atualizações, o site e a chave pública de licença.
# =====================================================================

$Global:AB_Config = @{
    # Repositório público onde o GitHub Actions publica cada versão
    Repo        = 'Marcelosoapy/soapy-boost'
    UpdateUrl   = 'https://github.com/Marcelosoapy/soapy-boost/releases/latest/download/latest.json'
    # Canal de TESTE: só os PCs desta lista recebem as versões de teste (antes de irem para todos)
    BetaUrl     = 'https://github.com/Marcelosoapy/soapy-boost/releases/download/beta/latest.json'
    BetaMachines = @('5A50-1DA3-120B-66B3')
    # Site (Cloudflare Pages). Troque pelo domínio próprio quando tiver
    SiteUrl     = 'https://soapyboost.com.br'
    PricingUrl  = 'https://soapyboost.com.br/#precos'
    SupportUrl  = 'https://soapyboost.com.br/#faq'
    AccountUrl  = 'https://soapyboost.com.br/conta'
    # Servidor de licenças (Supabase): renova o código das assinaturas sozinho
    LicenseApi  = 'https://zndnjocydwxtfdujteuz.supabase.co/functions/v1/license'
    LicenseApiKey = 'sb_publishable_RiKdhMwLCqugFswU-U0BPQ_qGLt9Wlx'
    # Chave PÚBLICA RSA-2048 que confere os códigos de ativação.
    # A chave PRIVADA nunca entra no repositório: fica só com o dono do produto.
    LicenseKey  = @{
        Modulus  = 'mYhpTevt/2KmgDZsaUATmIhMyRfGkVx1uKRZYoX6mz93V2vhx3Le27NVsugTdl+3MoVt47Lu1AM4oyIz3ff7bFmf7YLTxm8wXba0d+Rb98KpcXvzgga/t5g/xO+AYkiAMZnP3bpzXCNjK16NmSLILI2U4mDbCLXmpdx5/vkBg27Wqe7hGxuZB39vgW2qmw1hPjhMz2XrGokzqn/+oeH1NYm8pHS30Rjc7DwNazoK8V69E6O8ybpZ2RMJeup/9HjyIIG0BsPnJ3zWgDPkNinJ4vDx/XvL5px9lVmo6TkDiS40TM4IFDdaHV1T9Ulk7OFed9K86AWDuXbZK7Njguq4pQ=='
        Exponent = 'AQAB'
    }
}
