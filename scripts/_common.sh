#!/bin/bash

#=================================================
# COMMON VARIABLES AND CUSTOM HELPERS
#=================================================

setup_dex() {
    # List the Dex apps installed on the system
    dex_apps="$(yunohost app list -f --output-as json | jq -r '[ .apps[] | select(.manifest.id == "dex") ]')"
    dex="${dex:-dex}"

    # If there are no Dex app installed
    if [ $(jq -r '[ .[] | select(.manifest.id == "dex").id ] | length' <<< $dex_apps) -eq 0 ]
    then
        ynh_die "The apps needs at least one Dex instance to be installed. Install or restore one first."
    # Else if the configured Dex app is not in the list, default to the first one and display a warning
    elif [ $(jq --arg dex $dex -r '[ .[] | select(.id == $dex) ] | length' <<< $dex_apps) -ne 1 ]
    then
        dex="$(jq -r 'sort_by(.id) | first.id' <<< $dex_apps)"
        ynh_print_warn "The dex app was not set up, or the one initially set up for $app has not been found. Reconfiguring with $dex"
        ynh_app_setting_set --key=dex --value=$dex
    fi

    # Make sure that the Dex version is compatible
    dex_version=$(yunohost app info $dex --output-as json | jq -r '.version')
    if dpkg --compare-versions "${dex_version#v}" lt "2.42.1~ynh4"; then
        ynh_die "You need to upgrade $dex to v2.42.1~ynh4 and above first."
    fi

    # Prepare the variables
    dex_install_dir="$(ynh_app_setting_get --app $dex --key install_dir)"
    dex_domain="$(ynh_app_setting_get --app $dex --key domain)"
    dex_path="$(ynh_app_setting_get --app $dex --key path)"
    # Callback of NetBird's embedded IdP, which uses Dex as an upstream OIDC connector
    oidc_callback="https://$domain/oauth2/callback"

    # Must match dex_ynh's issuer exactly (its config template is https://__DOMAIN____PATH__)
    dex_issuer="https://${dex_domain}${dex_path}"

    # Store the variables
    ynh_app_setting_set         --key=dex_install_dir       --value="$dex_install_dir"
    ynh_app_setting_set         --key=dex_issuer            --value="$dex_issuer"
    ynh_app_setting_set_default --key=oidc_name             --value="$app"
    ynh_app_setting_set         --key=oidc_callback         --value="$oidc_callback"
    ynh_app_setting_set_default --key=oidc_secret           --value="$(ynh_string_random --length=32 --filter='A-F0-9')"

    # Add the configuration file for the app in Dex
    bash "$dex_install_dir/add_config.sh" $app $oidc_name $oidc_callback $oidc_secret
}

# Extract netbird-mgmt, netbird-signal, netbird-relay and the dashboard static files
netbird_install_bins() {
    # Upstream ships the servers and the dashboard only as Docker images: the tags
    # are read from the (non-prefetched) sources in the manifest, kept there for the autoupdater.
    local netbird_version dashboard_version build="$install_dir/build"
    netbird_version=$(ynh_app_upstream_version)
    dashboard_version=$(ynh_read_manifest "resources.sources.dashboard.url" | sed -E 's|.*/(v[^/]+)\.tar\.gz$|\1|')
    ynh_safe_rm "$build"
    mkdir -p "$install_dir/bin"

    local component
    for component in management signal relay; do
        ynh_docker_image_extract --dest_dir="$build/$component" --image_spec="netbirdio/$component:$netbird_version"
    done
    mv -f "$build/management/go/bin/netbird-mgmt" "$build/signal/go/bin/netbird-signal" \
        "$build/relay/go/bin/netbird-relay" "$install_dir/bin/"

    ynh_docker_image_extract --dest_dir="$build/dashboard" --image_spec="netbirdio/dashboard:$dashboard_version"
    ynh_safe_rm "$install_dir/www"
    mv "$build/dashboard/usr/share/nginx/html" "$install_dir/www"
    ynh_safe_rm "$build"

    chmod 750 "$install_dir"
    chmod -R o-rwx "$install_dir"
    chmod 750 "$install_dir"/bin/*
    chown -R "$app:www-data" "$install_dir"
}

# Same substitution as upstream's docker/init_react_envs.sh: placeholders are
# replaced in place, so this must run on a fresh extract.
netbird_configure_dashboard() {
    export USE_AUTH0=false
    export AUTH_AUDIENCE=netbird-dashboard
    export AUTH_CLIENT_ID=netbird-dashboard
    export AUTH_CLIENT_SECRET=""
    export AUTH_AUTHORITY="https://$domain/oauth2"
    export AUTH_SUPPORTED_SCOPES="openid profile email groups"
    export AUTH_REDIRECT_URI=/nb-auth
    export AUTH_SILENT_REDIRECT_URI=/nb-silent-auth
    export NETBIRD_MGMT_API_ENDPOINT="https://$domain"
    export NETBIRD_MGMT_GRPC_API_ENDPOINT="https://$domain"
    export NETBIRD_TOKEN_SOURCE=accessToken
    export NETBIRD_DRAG_QUERY_PARAMS=false
    export NETBIRD_LICENSED=false
    export NETBIRD_CLOUD=false
    export NETBIRD_AGENT_NETWORK_ONLY=false
    export NETBIRD_AGENT_NETWORK_ENABLED=false

    local env_str='$USE_AUTH0 $AUTH_AUDIENCE $AUTH_AUTHORITY $AUTH_CLIENT_ID $AUTH_CLIENT_SECRET $AUTH_SUPPORTED_SCOPES $NETBIRD_MGMT_API_ENDPOINT $NETBIRD_MGMT_GRPC_API_ENDPOINT $NETBIRD_HOTJAR_TRACK_ID $NETBIRD_GOOGLE_ANALYTICS_ID $NETBIRD_GOOGLE_TAG_MANAGER_ID $AUTH_REDIRECT_URI $AUTH_SILENT_REDIRECT_URI $NETBIRD_TOKEN_SOURCE $NETBIRD_DRAG_QUERY_PARAMS $NETBIRD_AUTH_SERVICE_URL $NETBIRD_WASM_PATH $NETBIRD_LICENSED $NETBIRD_CLOUD $NETBIRD_AGENT_NETWORK_ONLY $NETBIRD_AGENT_NETWORK_ENABLED $NETBIRD_HUBSPOT_PORTAL_ID $NETBIRD_HUBSPOT_SIGNUP_FORM_ID $NETBIRD_HUBSPOT_ONBOARDING_FORM_ID $NETBIRD_HUBSPOT_SURVEY_FORM_ID $NETBIRD_MATOMO_URL $NETBIRD_MATOMO_SITE_ID $NETBIRD_ANALYTICS_EXCLUDED_EMAILS $NETBIRD_ASSISTANT_API_ENDPOINT $NETBIRD_ANNOUNCEMENT'
    local www="$install_dir/www" f

    envsubst "$env_str" < "$www/OidcTrustedDomains.js.tmpl" > "$www/OidcTrustedDomains.js"
    for f in $(grep -R -l AUTH_SUPPORTED_SCOPES "$www"); do
        envsubst "$env_str" < "$f" > "$f.tmp"
        mv -f "$f.tmp" "$f"
    done
    chown -R "$app:www-data" "$www"
    chmod -R g+rX,o-rwx "$www"
}

netbird_secrets() {
    ynh_app_setting_set_default --key=relay_secret   --value="$(ynh_string_random --length=32)"
    ynh_app_setting_set_default --key=session_key    --value="$(ynh_string_random --length=32)"
    # base64 of 32 random bytes, the format netbird-mgmt generates itself (util/crypt)
    ynh_app_setting_set_default --key=datastore_key  --value="$(openssl rand -base64 32)"
    # Placeholder user of the embedded IdP: it ends upstream's "create the first admin" page,
    # which local logins (disabled) would need. Its password is never stored, it cannot log in;
    # the first user logging in through Dex creates the account and becomes its owner.
    ynh_app_setting_set_default --key=owner_hash     --value="$(ynh_string_random --length=32 | mkpasswd -m bcrypt -s)"
}

netbird_add_configs() {
    ynh_config_add --template="management.json" --destination="$install_dir/management.json"
    ynh_config_add --template="relay.env" --destination="$install_dir/relay.env"
    chmod 600 "$install_dir/management.json" "$install_dir/relay.env"
    chown "$app:$app" "$install_dir/management.json" "$install_dir/relay.env"

    ynh_config_add_nginx

    local service
    for service in management signal relay; do
        ynh_config_add_systemd --service="$app-$service" --template="$service.service"
    done
    mkdir -p "/var/log/$app"
    chown -R "$app:$app" "/var/log/$app"
    ynh_config_add_logrotate

    netbird_register_services
}

netbird_register_services() {
    yunohost service add "$app-management" --description="NetBird management server" --log="/var/log/$app/management.log"
    yunohost service add "$app-signal" --description="NetBird signal server" --log="/var/log/$app/signal.log"
    yunohost service add "$app-relay" --description="NetBird relay and STUN server" --log="/var/log/$app/relay.log" --needs_exposed_ports "$port_stun"
}

netbird_services() {
    local action=$1 service
    for service in signal relay; do
        ynh_systemctl --service="$app-$service" --action="$action"
    done
    if [ "$action" = "stop" ]; then
        ynh_systemctl --service="$app-management" --action=stop
    else
        # First start downloads the GeoLite databases before listening
        ynh_systemctl --service="$app-management" --action="$action" \
            --wait_until="running HTTP server and gRPC server" --log_path="/var/log/$app/management.log" --timeout=300
    fi
}
