/*
    SPDX-FileCopyrightText: 2026 KDE Contributors

    SPDX-License-Identifier: LGPL-2.1-only OR LGPL-3.0-only OR LicenseRef-KDE-Accepted-LGPL
*/

#include <QAbstractItemModelTester>
#include <QAbstractListModel>
#include <QFile>
#include <QTemporaryDir>
#include <QTest>

#include <KConfigLoader>

#include "../src/sortedsystemtraymodel.h"
#include "../src/systemtraymodel.h"
#include "../src/systemtraysettings.h"

using namespace Qt::StringLiterals;

namespace
{
struct FakeTrayItem {
    QString displayText;
    QString itemType;
    QString itemId;
    QString category;
    QString dataEngineSource;
};

class FakeTrayModel : public QAbstractListModel
{
    Q_OBJECT
public:
    explicit FakeTrayModel(QObject *parent = nullptr)
        : QAbstractListModel(parent)
    {
    }

    int rowCount(const QModelIndex &parent = QModelIndex()) const override
    {
        return parent.isValid() ? 0 : m_items.size();
    }

    QVariant data(const QModelIndex &index, int role = Qt::DisplayRole) const override
    {
        if (!index.isValid() || index.row() < 0 || index.row() >= m_items.size()) {
            return {};
        }
        const FakeTrayItem &item = m_items[index.row()];
        switch (role) {
        case Qt::DisplayRole:
            return item.displayText;
        case static_cast<int>(BaseModel::BaseRole::ItemType):
            return item.itemType;
        case static_cast<int>(BaseModel::BaseRole::ItemId):
            return item.itemId;
        case static_cast<int>(BaseModel::BaseRole::Category):
            return item.category;
        case static_cast<int>(StatusNotifierModel::Role::DataEngineSource):
            return item.dataEngineSource;
        default:
            return {};
        }
    }

    void appendItem(const FakeTrayItem &item)
    {
        const int row = m_items.size();
        beginInsertRows(QModelIndex(), row, row);
        m_items.append(item);
        endInsertRows();
    }

    void removeRowAt(int row)
    {
        beginRemoveRows(QModelIndex(), row, row);
        m_items.removeAt(row);
        endRemoveRows();
    }

private:
    QList<FakeTrayItem> m_items;
};

QStringList orderedIds(const QAbstractItemModel *model)
{
    QStringList ids;
    ids.reserve(model->rowCount());
    for (int i = 0; i < model->rowCount(); ++i) {
        ids.append(model->index(i, 0).data(static_cast<int>(BaseModel::BaseRole::ItemId)).toString());
    }
    return ids;
}

QStringList orderedSources(const QAbstractItemModel *model)
{
    QStringList sources;
    sources.reserve(model->rowCount());
    for (int i = 0; i < model->rowCount(); ++i) {
        sources.append(model->index(i, 0).data(static_cast<int>(StatusNotifierModel::Role::DataEngineSource)).toString());
    }
    return sources;
}
} // namespace

class SortedSystemTrayModelTest : public QObject
{
    Q_OBJECT
private Q_SLOTS:
    void testAutomaticAndManualOrdering();
    void testMergeVisibleOrderPreservesHiddenAndOffline();
    void testDuplicateItemIdsAndRuntimeOrder();
    void testDynamicInsertAndRemoveWithManualOrder();
    void testPersistenceAcrossReload();
};

void SortedSystemTrayModelTest::testAutomaticAndManualOrdering()
{
    QTemporaryDir tempDir;
    QVERIFY(tempDir.isValid());
    const QString configPath = tempDir.filePath(u"systrayrc"_s);
    const QString schemaPath = QFINDTESTDATA("../src/main.xml");
    QFile schemaFile(schemaPath);
    KConfigLoader loader(configPath, &schemaFile);
    SystemTraySettings settings(&loader);

    FakeTrayModel source;
    source.appendItem({u"Volume"_s, u"Plasmoid"_s, u"org.kde.plasma.volume"_s, u"Hardware"_s, {}});
    source.appendItem({u"Network"_s, u"Plasmoid"_s, u"org.kde.plasma.networkmanagement"_s, u"SystemServices"_s, {}});
    source.appendItem({u"Notifications"_s, u"Plasmoid"_s, u"org.kde.plasma.notifications"_s, u"ApplicationStatus"_s, {}});
    source.appendItem({u"Chat"_s, u"StatusNotifier"_s, u"chat-app"_s, u"Communications"_s, u":1.10/StatusNotifierItem"_s});

    SortedSystemTrayModel trayModel(SortedSystemTrayModel::SortingType::SystemTray, &settings);
    trayModel.setSourceModel(&source);
    new QAbstractItemModelTester(&trayModel, QAbstractItemModelTester::FailureReportingMode::Fatal, &trayModel);

    // Default automatic order: notifications first, then category order
    QCOMPARE(settings.isManualIconOrder(), false);
    QCOMPARE(orderedIds(&trayModel),
             (QStringList{u"org.kde.plasma.notifications"_s, u"chat-app"_s, u"org.kde.plasma.networkmanagement"_s, u"org.kde.plasma.volume"_s}));

    // ConfigurationPage model must keep alphabetical category sorting even when manual order is enabled
    SortedSystemTrayModel configModel(SortedSystemTrayModel::SortingType::ConfigurationPage, &settings);
    configModel.setSourceModel(&source);

    // First manual reorder: move notifications to the end, volume to the front
    const QStringList manualOrder = {
        u"org.kde.plasma.volume"_s,
        u"org.kde.plasma.networkmanagement"_s,
        u"chat-app"_s,
        u"org.kde.plasma.notifications"_s,
    };
    settings.setManualIconOrderAndOrder(true, manualOrder);

    QCOMPARE(settings.isManualIconOrder(), true);
    QCOMPARE(orderedIds(&trayModel), manualOrder);
    // Config model unaffected: ApplicationStatus < Communications < Hardware < SystemServices
    QCOMPARE(orderedIds(&configModel),
             (QStringList{u"org.kde.plasma.notifications"_s, u"chat-app"_s, u"org.kde.plasma.volume"_s, u"org.kde.plasma.networkmanagement"_s}));
}

void SortedSystemTrayModelTest::testMergeVisibleOrderPreservesHiddenAndOffline()
{
    const QStringList existing = {
        u"hidden1"_s,
        u"visA"_s,
        u"offline1"_s,
        u"visB"_s,
        u"hidden2"_s,
        u"visC"_s,
    };
    const QStringList newVisible = {
        u"visC"_s,
        u"visA"_s,
        u"visB"_s,
    };

    const QStringList merged = SortedSystemTrayModel::mergeVisibleOrder(existing, newVisible);
    QCOMPARE(merged,
             (QStringList{
                 u"hidden1"_s,
                 u"visC"_s,
                 u"offline1"_s,
                 u"visA"_s,
                 u"hidden2"_s,
                 u"visB"_s,
             }));

    // New visible item not previously in existing order
    const QStringList withNew = {
        u"visNew"_s,
        u"visA"_s,
        u"visB"_s,
        u"visC"_s,
    };
    const QStringList mergedWithNew = SortedSystemTrayModel::mergeVisibleOrder(existing, withNew);
    QCOMPARE(mergedWithNew,
             (QStringList{
                 u"hidden1"_s,
                 u"visNew"_s,
                 u"offline1"_s,
                 u"visA"_s,
                 u"hidden2"_s,
                 u"visB"_s,
                 u"visC"_s,
             }));
}

void SortedSystemTrayModelTest::testDuplicateItemIdsAndRuntimeOrder()
{
    QTemporaryDir tempDir;
    QVERIFY(tempDir.isValid());
    const QString configPath = tempDir.filePath(u"systrayrc"_s);
    const QString schemaPath = QFINDTESTDATA("../src/main.xml");
    QFile schemaFile(schemaPath);
    KConfigLoader loader(configPath, &schemaFile);
    SystemTraySettings settings(&loader);

    FakeTrayModel source;
    source.appendItem({u"App A"_s, u"StatusNotifier"_s, u"dup-app"_s, u"ApplicationStatus"_s, u":1.100/StatusNotifierItem"_s});
    source.appendItem({u"Volume"_s, u"Plasmoid"_s, u"org.kde.plasma.volume"_s, u"Hardware"_s, {}});
    source.appendItem({u"App B"_s, u"StatusNotifier"_s, u"dup-app"_s, u"ApplicationStatus"_s, u":1.200/StatusNotifierItem"_s});

    SortedSystemTrayModel trayModel(SortedSystemTrayModel::SortingType::SystemTray, &settings);
    trayModel.setSourceModel(&source);
    new QAbstractItemModelTester(&trayModel, QAbstractItemModelTester::FailureReportingMode::Fatal, &trayModel);

    // Put :1.200 first, then volume, then :1.100. Persisted iconOrder contains ONLY itemIds, never D-Bus names.
    const QStringList persistedIds = {u"dup-app"_s, u"org.kde.plasma.volume"_s, u"dup-app"_s};
    const QStringList runtimeKeys = {u"sni::1.200/StatusNotifierItem"_s, u"plasmoid:org.kde.plasma.volume"_s, u"sni::1.100/StatusNotifierItem"_s};

    trayModel.setRuntimeOrder(runtimeKeys);
    settings.setManualIconOrderAndOrder(true, persistedIds);

    QCOMPARE(orderedIds(&trayModel), persistedIds);
    QCOMPARE(orderedSources(&trayModel), (QStringList{u":1.200/StatusNotifierItem"_s, QString(), u":1.100/StatusNotifierItem"_s}));
    for (const QString &savedId : settings.iconOrder()) {
        QVERIFY(!savedId.contains(u":1."_s));
    }
}

void SortedSystemTrayModelTest::testDynamicInsertAndRemoveWithManualOrder()
{
    QTemporaryDir tempDir;
    QVERIFY(tempDir.isValid());
    const QString configPath = tempDir.filePath(u"systrayrc"_s);
    const QString schemaPath = QFINDTESTDATA("../src/main.xml");
    QFile schemaFile(schemaPath);
    KConfigLoader loader(configPath, &schemaFile);
    SystemTraySettings settings(&loader);
    settings.setManualIconOrderAndOrder(true, {u"org.kde.plasma.volume"_s, u"org.kde.plasma.networkmanagement"_s});

    FakeTrayModel source;
    source.appendItem({u"Network"_s, u"Plasmoid"_s, u"org.kde.plasma.networkmanagement"_s, u"SystemServices"_s, {}});
    source.appendItem({u"Volume"_s, u"Plasmoid"_s, u"org.kde.plasma.volume"_s, u"Hardware"_s, {}});

    SortedSystemTrayModel trayModel(SortedSystemTrayModel::SortingType::SystemTray, &settings);
    trayModel.setSourceModel(&source);
    new QAbstractItemModelTester(&trayModel, QAbstractItemModelTester::FailureReportingMode::Fatal, &trayModel);

    QCOMPARE(orderedIds(&trayModel), (QStringList{u"org.kde.plasma.volume"_s, u"org.kde.plasma.networkmanagement"_s}));

    // Insert a brand-new icon not in iconOrder -> appended deterministically at the end
    source.appendItem({u"New App"_s, u"StatusNotifier"_s, u"new-app"_s, u"ApplicationStatus"_s, u":1.300/StatusNotifierItem"_s});
    QCOMPARE(orderedIds(&trayModel), (QStringList{u"org.kde.plasma.volume"_s, u"org.kde.plasma.networkmanagement"_s, u"new-app"_s}));

    // Remove volume -> remaining custom order + new item stay stable
    source.removeRowAt(1);
    QCOMPARE(orderedIds(&trayModel), (QStringList{u"org.kde.plasma.networkmanagement"_s, u"new-app"_s}));
}

void SortedSystemTrayModelTest::testPersistenceAcrossReload()
{
    QTemporaryDir tempDir;
    QVERIFY(tempDir.isValid());
    const QString configPath = tempDir.filePath(u"systrayrc"_s);
    const QString schemaPath = QFINDTESTDATA("../src/main.xml");

    const QStringList expectedOrder = {
        u"org.kde.plasma.volume"_s,
        u"chat-app"_s,
        u"org.kde.plasma.notifications"_s,
    };

    {
        QFile schemaFile(schemaPath);
        KConfigLoader loader(configPath, &schemaFile);
        SystemTraySettings settings(&loader);
        settings.setManualIconOrderAndOrder(true, expectedOrder);
    }

    {
        QFile schemaFile(schemaPath);
        KConfigLoader reloadedLoader(configPath, &schemaFile);
        SystemTraySettings reloadedSettings(&reloadedLoader);
        QCOMPARE(reloadedSettings.isManualIconOrder(), true);
        QCOMPARE(reloadedSettings.iconOrder(), expectedOrder);

        FakeTrayModel source;
        source.appendItem({u"Notifications"_s, u"Plasmoid"_s, u"org.kde.plasma.notifications"_s, u"ApplicationStatus"_s, {}});
        source.appendItem({u"Chat"_s, u"StatusNotifier"_s, u"chat-app"_s, u"Communications"_s, u":1.10/StatusNotifierItem"_s});
        source.appendItem({u"Volume"_s, u"Plasmoid"_s, u"org.kde.plasma.volume"_s, u"Hardware"_s, {}});

        SortedSystemTrayModel trayModel(SortedSystemTrayModel::SortingType::SystemTray, &reloadedSettings);
        trayModel.setSourceModel(&source);
        QCOMPARE(orderedIds(&trayModel), expectedOrder);
    }
}

QTEST_MAIN(SortedSystemTrayModelTest)

#include "sortedsystemtraymodeltest.moc"
