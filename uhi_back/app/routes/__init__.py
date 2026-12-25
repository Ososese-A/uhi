def register_routes(api):
    from app.routes.auth.auth import register_routes as register_auth_routes
    from app.routes.chats.chats import register_routes as register_chat_routes
    from app.routes.me.me import register_routes as register_me_routes
    from app.routes.webhooks.whatsapp import register_routes as register_webhook_routes

    register_auth_routes(api)
    register_chat_routes(api)
    register_me_routes(api)
    register_webhook_routes(api)
