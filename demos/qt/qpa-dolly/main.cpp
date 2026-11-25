// SPDX-License-Identifier: LGPL-3.0-only OR GPL-2.0-only OR GPL-3.0-only

#include <qpa/qplatformintegrationplugin.h>
#include "qdolly.h"

QT_BEGIN_NAMESPACE

class QDollyIntegrationPlugin : public QPlatformIntegrationPlugin
{
    Q_OBJECT
    Q_PLUGIN_METADATA(IID QPlatformIntegrationFactoryInterface_iid FILE "dolly.json")
public:
    QPlatformIntegration *create(const QString &system, const QStringList &) override
    {
        return system.compare(QLatin1StringView("dolly"), Qt::CaseInsensitive) == 0 ? QDollyIntegration::create() : nullptr;
    }
};

QT_END_NAMESPACE

#include "main.moc"
