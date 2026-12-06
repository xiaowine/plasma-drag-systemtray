/*
    SPDX-FileCopyrightText: 2019 Konrad Materka <materka@gmail.com>

    SPDX-License-Identifier: GPL-2.0-or-later
*/

#pragma once

#include <QHash>
#include <QList>
#include <QPointer>
#include <QSortFilterProxyModel>
#include <QStringList>

class SystemTraySettings;

class SortedSystemTrayModel : public QSortFilterProxyModel
{
    Q_OBJECT
public:
    enum class SortingType {
        ConfigurationPage,
        SystemTray,
    };

    explicit SortedSystemTrayModel(SortingType sorting, QPointer<SystemTraySettings> settings = nullptr, QObject *parent = nullptr);

    void setSourceModel(QAbstractItemModel *sourceModel) override;

    void setRuntimeOrder(const QStringList &runtimeKeys);

    static QString runtimeKeyForIndex(const QModelIndex &sourceIndex);
    static QStringList mergeVisibleOrder(const QStringList &existingOrder, const QStringList &visibleItemIds);

protected:
    bool lessThan(const QModelIndex &source_left, const QModelIndex &source_right) const override;

private Q_SLOTS:
    void onConfigurationChanged();
    void markRankCacheDirty();

private:
    bool lessThanConfigurationPage(const QModelIndex &left, const QModelIndex &right) const;
    bool lessThanSystemTray(const QModelIndex &left, const QModelIndex &right) const;
    bool lessThanAutomatic(const QModelIndex &left, const QModelIndex &right) const;

    int compareCategoriesAlphabetically(const QModelIndex &left, const QModelIndex &right) const;
    int compareCategoriesOrderly(const QModelIndex &left, const QModelIndex &right) const;

    int rankForSourceIndex(const QModelIndex &sourceIndex) const;
    void rebuildOrderRankCache() const;

    SortingType m_sorting;
    QPointer<SystemTraySettings> m_settings;
    bool m_manualIconOrder = false;
    QStringList m_iconOrder;
    QHash<QString, int> m_runtimeOrder;

    mutable bool m_rankCacheDirty = true;
    mutable QList<int> m_sourceRowRanks;
};
