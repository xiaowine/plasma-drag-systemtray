/*
    SPDX-FileCopyrightText: 2019 Konrad Materka <materka@gmail.com>

    SPDX-License-Identifier: GPL-2.0-or-later
*/

#include "sortedsystemtraymodel.h"
#include "debug.h"
#include "systemtraymodel.h"
#include "systemtraysettings.h"

#include <QList>

#include <algorithm>
#include <limits>

static const QList<QString> s_categoryOrder = {
    QStringLiteral("UnknownCategory"),
    QStringLiteral("ApplicationStatus"),
    QStringLiteral("Communications"),
    QStringLiteral("SystemServices"),
    QStringLiteral("Hardware"),
};

SortedSystemTrayModel::SortedSystemTrayModel(SortingType sorting, QPointer<SystemTraySettings> settings, QObject *parent)
    : QSortFilterProxyModel(parent)
    , m_sorting(sorting)
    , m_settings(settings)
{
    if (m_settings && m_sorting == SortingType::SystemTray) {
        m_manualIconOrder = m_settings->isManualIconOrder();
        m_iconOrder = m_settings->iconOrder();
        connect(m_settings, &SystemTraySettings::configurationChanged, this, &SortedSystemTrayModel::onConfigurationChanged);
    }

    setSortLocaleAware(true);
    sort(0);
}

void SortedSystemTrayModel::setSourceModel(QAbstractItemModel *newSourceModel)
{
    if (sourceModel()) {
        disconnect(sourceModel(), nullptr, this, nullptr);
    }

    m_rankCacheDirty = true;
    m_sourceRowRanks.clear();

    QSortFilterProxyModel::setSourceModel(newSourceModel);

    if (newSourceModel && m_sorting == SortingType::SystemTray) {
        connect(newSourceModel, &QAbstractItemModel::rowsInserted, this, &SortedSystemTrayModel::markRankCacheDirty);
        connect(newSourceModel, &QAbstractItemModel::rowsRemoved, this, &SortedSystemTrayModel::markRankCacheDirty);
        connect(newSourceModel, &QAbstractItemModel::modelReset, this, &SortedSystemTrayModel::markRankCacheDirty);
        connect(newSourceModel, &QAbstractItemModel::layoutChanged, this, &SortedSystemTrayModel::markRankCacheDirty);
        connect(newSourceModel, &QAbstractItemModel::dataChanged, this, [this](const QModelIndex &, const QModelIndex &, const QList<int> &roles) {
            if (roles.isEmpty() || roles.contains(static_cast<int>(BaseModel::BaseRole::ItemId))
                || roles.contains(static_cast<int>(StatusNotifierModel::Role::DataEngineSource))) {
                m_rankCacheDirty = true;
                if (m_manualIconOrder) {
                    invalidate();
                }
            }
        });
    }
}

void SortedSystemTrayModel::setRuntimeOrder(const QStringList &runtimeKeys)
{
    m_runtimeOrder.clear();
    m_runtimeOrder.reserve(runtimeKeys.size());
    for (int i = 0; i < runtimeKeys.size(); ++i) {
        if (!runtimeKeys[i].isEmpty()) {
            m_runtimeOrder.insert(runtimeKeys[i], i);
        }
    }
    m_rankCacheDirty = true;
    if (m_manualIconOrder && m_sorting == SortingType::SystemTray) {
        invalidate();
    }
}

QString SortedSystemTrayModel::runtimeKeyForIndex(const QModelIndex &sourceIndex)
{
    if (!sourceIndex.isValid()) {
        return {};
    }

    const QString itemType = sourceIndex.data(static_cast<int>(BaseModel::BaseRole::ItemType)).toString();
    const QString itemId = sourceIndex.data(static_cast<int>(BaseModel::BaseRole::ItemId)).toString();

    if (itemType == QLatin1String("StatusNotifier")) {
        const QString source = sourceIndex.data(static_cast<int>(StatusNotifierModel::Role::DataEngineSource)).toString();
        if (!source.isEmpty()) {
            return QStringLiteral("sni:") + source;
        }
        return QStringLiteral("sni:") + itemId + QLatin1Char('#') + QString::number(sourceIndex.row());
    }
    if (itemType == QLatin1String("Plasmoid")) {
        return QStringLiteral("plasmoid:") + itemId;
    }
    if (itemType == QLatin1String("BackgroundApp")) {
        return QStringLiteral("bg:") + itemId;
    }
    return itemType + QLatin1Char(':') + itemId + QLatin1Char('#') + QString::number(sourceIndex.row());
}

QStringList SortedSystemTrayModel::mergeVisibleOrder(const QStringList &existingOrder, const QStringList &visibleItemIds)
{
    QStringList cleanVisibleIds;
    cleanVisibleIds.reserve(visibleItemIds.size());
    QHash<QString, int> remainingVisible;
    for (const QString &id : visibleItemIds) {
        if (!id.isEmpty()) {
            cleanVisibleIds.append(id);
            remainingVisible[id] += 1;
        }
    }

    QList<bool> isVisibleSlot;
    isVisibleSlot.reserve(existingOrder.size());
    for (const QString &id : existingOrder) {
        auto it = remainingVisible.find(id);
        if (it != remainingVisible.end() && it.value() > 0) {
            it.value() -= 1;
            isVisibleSlot.append(true);
        } else {
            isVisibleSlot.append(false);
        }
    }

    QStringList merged;
    merged.reserve(existingOrder.size() + cleanVisibleIds.size());
    int visibleCursor = 0;
    for (int i = 0; i < existingOrder.size(); ++i) {
        if (isVisibleSlot[i]) {
            if (visibleCursor < cleanVisibleIds.size()) {
                merged.append(cleanVisibleIds[visibleCursor++]);
            }
        } else {
            merged.append(existingOrder[i]);
        }
    }
    while (visibleCursor < cleanVisibleIds.size()) {
        merged.append(cleanVisibleIds[visibleCursor++]);
    }

    return merged;
}

void SortedSystemTrayModel::onConfigurationChanged()
{
    if (!m_settings || m_sorting != SortingType::SystemTray) {
        return;
    }

    const bool newManual = m_settings->isManualIconOrder();
    const QStringList newOrder = m_settings->iconOrder();
    if (newManual != m_manualIconOrder || newOrder != m_iconOrder) {
        m_manualIconOrder = newManual;
        m_iconOrder = newOrder;
        m_rankCacheDirty = true;
        invalidate();
    }
}

void SortedSystemTrayModel::markRankCacheDirty()
{
    m_rankCacheDirty = true;
}

bool SortedSystemTrayModel::lessThan(const QModelIndex &left, const QModelIndex &right) const
{
    switch (m_sorting) {
    case SortedSystemTrayModel::SortingType::ConfigurationPage:
        return lessThanConfigurationPage(left, right);
    case SortedSystemTrayModel::SortingType::SystemTray:
        return lessThanSystemTray(left, right);
    }

    return QSortFilterProxyModel::lessThan(left, right);
}

bool SortedSystemTrayModel::lessThanConfigurationPage(const QModelIndex &left, const QModelIndex &right) const
{
    const int categoriesComparison = compareCategoriesAlphabetically(left, right);
    if (categoriesComparison == 0) {
        return QSortFilterProxyModel::lessThan(left, right);
    } else {
        return categoriesComparison < 0;
    }
}

bool SortedSystemTrayModel::lessThanSystemTray(const QModelIndex &left, const QModelIndex &right) const
{
    if (m_manualIconOrder) {
        const int leftRank = rankForSourceIndex(left);
        const int rightRank = rankForSourceIndex(right);
        if (leftRank != rightRank) {
            return leftRank < rightRank;
        }
        // Tie-break duplicate itemIds or unranked items with runtime order if available
        const int leftRuntime = m_runtimeOrder.value(runtimeKeyForIndex(left), std::numeric_limits<int>::max());
        const int rightRuntime = m_runtimeOrder.value(runtimeKeyForIndex(right), std::numeric_limits<int>::max());
        if (leftRuntime != rightRuntime) {
            return leftRuntime < rightRuntime;
        }
    }

    return lessThanAutomatic(left, right);
}

bool SortedSystemTrayModel::lessThanAutomatic(const QModelIndex &left, const QModelIndex &right) const
{
    QVariant itemIdLeft = left.data(static_cast<int>(BaseModel::BaseRole::ItemId));
    QVariant itemIdRight = right.data(static_cast<int>(BaseModel::BaseRole::ItemId));
    if (itemIdRight.toString() == QLatin1String("org.kde.plasma.notifications")) {
        // return false when at least right is "org.kde.plasma.notifications"
        return false;
    } else if (itemIdLeft.toString() == QLatin1String("org.kde.plasma.notifications")) {
        // return true when only left is "org.kde.plasma.notifications"
        return true;
    }

    const int categoriesComparison = compareCategoriesOrderly(left, right);
    if (categoriesComparison == 0) {
        return QSortFilterProxyModel::lessThan(left, right);
    } else {
        return categoriesComparison < 0;
    }
}

int SortedSystemTrayModel::rankForSourceIndex(const QModelIndex &sourceIndex) const
{
    if (!sourceIndex.isValid() || !sourceModel()) {
        return std::numeric_limits<int>::max();
    }

    const int rows = sourceModel()->rowCount();
    if (m_rankCacheDirty || m_sourceRowRanks.size() != rows || sourceIndex.row() >= m_sourceRowRanks.size()) {
        rebuildOrderRankCache();
    }

    if (sourceIndex.row() < 0 || sourceIndex.row() >= m_sourceRowRanks.size()) {
        return std::numeric_limits<int>::max();
    }
    return m_sourceRowRanks[sourceIndex.row()];
}

void SortedSystemTrayModel::rebuildOrderRankCache() const
{
    m_sourceRowRanks.clear();
    m_rankCacheDirty = false;

    if (!sourceModel()) {
        return;
    }

    const int rows = sourceModel()->rowCount();
    m_sourceRowRanks.fill(std::numeric_limits<int>::max(), rows);

    if (!m_manualIconOrder || m_iconOrder.isEmpty() || rows == 0) {
        return;
    }

    QHash<QString, QList<int>> positionsById;
    positionsById.reserve(m_iconOrder.size());
    for (int i = 0; i < m_iconOrder.size(); ++i) {
        positionsById[m_iconOrder[i]].append(i);
    }

    QHash<QString, QList<int>> rowsById;
    for (int row = 0; row < rows; ++row) {
        const QModelIndex idx = sourceModel()->index(row, 0);
        const QString itemId = idx.data(static_cast<int>(BaseModel::BaseRole::ItemId)).toString();
        if (!itemId.isEmpty() && positionsById.contains(itemId)) {
            rowsById[itemId].append(row);
        }
    }

    for (auto it = rowsById.begin(); it != rowsById.end(); ++it) {
        QList<int> &groupRows = it.value();
        const QList<int> &positions = positionsById.value(it.key());
        if (groupRows.size() > 1) {
            std::sort(groupRows.begin(), groupRows.end(), [this](int rowA, int rowB) {
                const QString keyA = runtimeKeyForIndex(sourceModel()->index(rowA, 0));
                const QString keyB = runtimeKeyForIndex(sourceModel()->index(rowB, 0));
                const int rtA = m_runtimeOrder.value(keyA, std::numeric_limits<int>::max());
                const int rtB = m_runtimeOrder.value(keyB, std::numeric_limits<int>::max());
                if (rtA != rtB) {
                    return rtA < rtB;
                }
                if (keyA != keyB) {
                    return keyA < keyB;
                }
                return rowA < rowB;
            });
        }
        const int assignCount = std::min(groupRows.size(), positions.size());
        for (int k = 0; k < assignCount; ++k) {
            m_sourceRowRanks[groupRows[k]] = positions[k];
        }
    }
}

int SortedSystemTrayModel::compareCategoriesAlphabetically(const QModelIndex &left, const QModelIndex &right) const
{
    QVariant leftData = left.data(static_cast<int>(BaseModel::BaseRole::Category));
    QString leftCategory = leftData.isNull() ? QStringLiteral("UnknownCategory") : leftData.toString();

    QVariant rightData = right.data(static_cast<int>(BaseModel::BaseRole::Category));
    QString rightCategory = rightData.isNull() ? QStringLiteral("UnknownCategory") : rightData.toString();

    return QString::localeAwareCompare(leftCategory, rightCategory);
}

int SortedSystemTrayModel::compareCategoriesOrderly(const QModelIndex &left, const QModelIndex &right) const
{
    QVariant leftData = left.data(static_cast<int>(BaseModel::BaseRole::Category));
    QString leftCategory = leftData.isNull() ? QStringLiteral("UnknownCategory") : leftData.toString();

    QVariant rightData = right.data(static_cast<int>(BaseModel::BaseRole::Category));
    QString rightCategory = rightData.isNull() ? QStringLiteral("UnknownCategory") : rightData.toString();

    int leftIndex = s_categoryOrder.indexOf(leftCategory);
    if (leftIndex == -1) {
        leftIndex = s_categoryOrder.indexOf(QStringLiteral("UnknownCategory"));
    }

    int rightIndex = s_categoryOrder.indexOf(rightCategory);
    if (rightIndex == -1) {
        rightIndex = s_categoryOrder.indexOf(QStringLiteral("UnknownCategory"));
    }

    return leftIndex - rightIndex;
}

#include "moc_sortedsystemtraymodel.cpp"
